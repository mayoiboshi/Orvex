import React from 'react';
import TestRenderer, {act} from 'react-test-renderer';
import {Alert, Text} from 'react-native';
import {downloadBridge} from '../downloads/downloadBridge';
import type {MediaServerConfig} from './mediaServerTypes';
import type {OpenListMediaClient} from './openListMediaClient';
import {RemoteTreeBrowser} from './RemoteTreeBrowser';
import type {ThunderClient} from './thunderClient';
import type {WebdavClient} from './webdavClient';

jest.mock('../downloads/downloadBridge', () => ({
  downloadBridge: {
    isSupported: jest.fn(() => true),
    addHttpDownload: jest.fn(async () => ({taskId: 'dl-1'})),
  },
}));

const openlistServer: MediaServerConfig = {
  id: 'ol-1',
  kind: 'openlist',
  name: '家庭 OpenList',
  baseUrl: 'https://alist.example.com',
  rootPath: '/迅雷云盘',
  transportMode: 'proxy',
  enabled: true,
};

const webdavServer: MediaServerConfig = {
  id: 'wd-1',
  kind: 'webdav',
  name: '极空间',
  baseUrl: 'https://nas.example.com/dav',
  username: 'alex',
  accessToken: 'secret-pass',
  rootPath: '/Anime',
  enabled: true,
};

const thunderServer: MediaServerConfig = {
  id: 'th-1',
  kind: 'thunder',
  name: '迅雷云盘',
  baseUrl: 'https://api-pan.xunlei.com',
  accessToken: '{"accessToken":"tok-1"}',
  rootPath: '/',
  enabled: true,
};

describe('RemoteTreeBrowser', () => {
  beforeEach(() => {
    jest.clearAllMocks();
  });

  it('browses OpenList directory lazily, plays with同目录队列 and caches locally', async () => {
    const listDirectory = jest.fn(async (_server: MediaServerConfig, dirPath: string) => {
      if (dirPath === '/迅雷云盘') {
        return [
          {id: '/迅雷云盘/2026新番', name: '2026新番', path: '/迅雷云盘/2026新番', isDir: true, size: 0, isVideo: false},
        ];
      }
      return [
        {
          id: '/迅雷云盘/2026新番/Ep01.mkv',
          name: 'Ep01.mkv',
          path: '/迅雷云盘/2026新番/Ep01.mkv',
          isDir: false,
          size: 1024,
          sign: 's1',
          isVideo: true,
          subtitleEntries: [{name: 'Ep01.ass', path: '/迅雷云盘/2026新番/Ep01.ass', sign: 'sub1'}],
        },
        {
          id: '/迅雷云盘/2026新番/Ep02.mkv',
          name: 'Ep02.mkv',
          path: '/迅雷云盘/2026新番/Ep02.mkv',
          isDir: false,
          size: 2048,
          sign: 's2',
          isVideo: true,
        },
      ];
    });
    const resolvePlayback = jest.fn(async () => ({
      name: 'Ep01.mkv',
      size: 1024,
      streamUrl: 'https://alist.example.com/p/%E8%BF%85%E9%9B%B7%E4%BA%91%E7%9B%98/2026%E6%96%B0%E7%95%AA/Ep01.mkv?sign=s1',
      isProxy: true,
      subtitles: [{url: 'https://alist.example.com/p/sub.ass?sign=sub1', title: 'Ep01.ass', isDefault: true}],
    }));
    const buildQueuedEntryUrl = jest.fn((_s: MediaServerConfig, e: {path: string}) => `https://alist.example.com/p${e.path}`);
    const openListClient = {listDirectory, resolvePlayback, buildQueuedEntryUrl} as unknown as OpenListMediaClient;
    const webdavClient = {} as unknown as WebdavClient;
    const onPlayRemote = jest.fn();
    const alertSpy = jest.spyOn(Alert, 'alert').mockImplementation(() => undefined);

    let tree!: TestRenderer.ReactTestRenderer;
    await act(async () => {
      tree = TestRenderer.create(
        <RemoteTreeBrowser
          server={openlistServer}
          openListClient={openListClient}
          webdavClient={webdavClient}
          query=""
          dark={false}
          foreground="#111"
          secondary="#555"
          accent="#36C"
          onPlayRemote={onPlayRemote}
          onOpenServerSettings={jest.fn()}
        />,
      );
    });

    expect(listDirectory).toHaveBeenCalledWith(openlistServer, '/迅雷云盘', expect.any(Object), false);

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '进入目录 2026新番'}).props.onPress();
    });
    expect(listDirectory).toHaveBeenLastCalledWith(openlistServer, '/迅雷云盘/2026新番', expect.any(Object), false);
    expect(
      tree.root.findAllByType(Text).some(n => String(n.props.children).includes('外挂字幕 ×1')),
    ).toBe(true);

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '直接播放 Ep01.mkv'}).props.onPress();
    });
    expect(onPlayRemote).toHaveBeenCalledWith(
      expect.objectContaining({
        id: 'openlist:ol-1:/迅雷云盘/2026新番/Ep01.mkv',
        remoteSubtitles: [{url: 'https://alist.example.com/p/sub.ass?sign=sub1', title: 'Ep01.ass', isDefault: true}],
      }),
      0,
      expect.arrayContaining([
        expect.objectContaining({name: 'Ep01.mkv'}),
        expect.objectContaining({name: 'Ep02.mkv'}),
      ]),
      0,
    );

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '缓存到本地 Ep01.mkv'}).props.onPress();
    });
    expect(downloadBridge.addHttpDownload).toHaveBeenCalledWith(
      'https://alist.example.com/p/%E8%BF%85%E9%9B%B7%E4%BA%91%E7%9B%98/2026%E6%96%B0%E7%95%AA/Ep01.mkv?sign=s1',
      {title: 'Ep01.mkv'},
    );

    alertSpy.mockRestore();
    act(() => tree.unmount());
  });

  it('plays WebDAV entries with Keychain key ref and never leaks password in URL', async () => {
    const listDirectory = jest.fn(async () => [
      {
        id: '/Anime/EVA.mkv',
        name: 'EVA.mkv',
        path: '/Anime/EVA.mkv',
        isDir: false,
        size: 500,
        isVideo: true,
        subtitleEntries: [{name: 'EVA.ass', path: '/Anime/EVA.ass', url: 'https://nas.example.com/dav/Anime/EVA.ass'}],
      },
    ]);
    const buildWebdavFileUrl = jest.fn(() => 'https://nas.example.com/dav/Anime/EVA.mkv');
    const webdavClient = {listDirectory, buildWebdavFileUrl} as unknown as WebdavClient;
    const onPlayRemote = jest.fn();

    let tree!: TestRenderer.ReactTestRenderer;
    await act(async () => {
      tree = TestRenderer.create(
        <RemoteTreeBrowser
          server={webdavServer}
          openListClient={{} as unknown as OpenListMediaClient}
          webdavClient={webdavClient}
          query=""
          dark={false}
          foreground="#111"
          secondary="#555"
          accent="#36C"
          onPlayRemote={onPlayRemote}
          onOpenServerSettings={jest.fn()}
        />,
      );
    });

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '直接播放 EVA.mkv'}).props.onPress();
    });
    expect(onPlayRemote).toHaveBeenCalledWith(
      expect.objectContaining({
        id: 'webdav:wd-1:/Anime/EVA.mkv',
        relativePath: 'https://nas.example.com/dav/Anime/EVA.mkv',
        remoteHttpAuthKey: 'mediaServer.token.wd-1',
        remoteHttpAuthUser: 'alex',
      }),
      0,
      expect.any(Array),
      0,
    );

    act(() => tree.unmount());
  });

  it('browses Thunder directly, passes desktop User-Agent for play & cache, and exposes reauth action on error', async () => {
    const listDirectory = jest
      .fn()
      .mockRejectedValueOnce(new Error('迅雷风控验证码已过期'))
      .mockResolvedValueOnce([
        {
          id: 'vid-th-1',
          name: 'Frieren.mkv',
          path: '/Frieren.mkv',
          isDir: false,
          size: 4096,
          isVideo: true,
        },
      ]);
    const resolvePlayback = jest.fn(async () => ({
      name: 'Frieren.mkv',
      size: 4096,
      streamUrl: 'https://stream.xunlei.com/frieren.mp4',
      downloadUrl: 'https://dl.xunlei.com/frieren.mkv',
      userAgent: 'ThunderDesktopUA/1.0',
      subtitles: [],
    }));
    const thunderClient = {listDirectory, resolvePlayback} as unknown as ThunderClient;
    const onPlayRemote = jest.fn();
    const onReauthorizeThunder = jest.fn(async () => undefined);
    const alertSpy = jest.spyOn(Alert, 'alert').mockImplementation(() => undefined);

    let tree!: TestRenderer.ReactTestRenderer;
    await act(async () => {
      tree = TestRenderer.create(
        <RemoteTreeBrowser
          server={thunderServer}
          openListClient={{} as unknown as OpenListMediaClient}
          webdavClient={{} as unknown as WebdavClient}
          thunderClient={thunderClient}
          query=""
          dark={false}
          foreground="#111"
          secondary="#555"
          accent="#36C"
          onPlayRemote={onPlayRemote}
          onReauthorizeThunder={onReauthorizeThunder}
          onOpenServerSettings={jest.fn()}
        />,
      );
    });

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '刷新迅雷授权'}).props.onPress();
    });
    expect(onReauthorizeThunder).toHaveBeenCalledTimes(1);

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '直接播放 Frieren.mkv'}).props.onPress();
    });
    expect(onPlayRemote).toHaveBeenCalledWith(
      expect.objectContaining({
        id: 'thunder:th-1:/Frieren.mkv',
        relativePath: 'https://stream.xunlei.com/frieren.mp4',
        remoteHttpUserAgent: 'ThunderDesktopUA/1.0',
      }),
      0,
      expect.any(Array),
      0,
    );

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '缓存到本地 Frieren.mkv'}).props.onPress();
    });
    expect(downloadBridge.addHttpDownload).toHaveBeenCalledWith(
      'https://dl.xunlei.com/frieren.mkv',
      {title: 'Frieren.mkv', headers: {'User-Agent': 'ThunderDesktopUA/1.0'}},
    );

    alertSpy.mockRestore();
    act(() => tree.unmount());
  });
});
