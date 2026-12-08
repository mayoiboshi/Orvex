import React from 'react';
import TestRenderer, {act} from 'react-test-renderer';
import {Text} from 'react-native';
import {MediaServerModal} from './MediaServerModal';
import * as thunderAuthBridge from './thunderAuthBridge';
import type {MediaServersController} from './useMediaServers';

jest.mock('react-native-safe-area-context', () => ({
  useSafeAreaInsets: () => ({top: 0, bottom: 0, left: 0, right: 0}),
}));
jest.mock('../native/OrvexGlassSurface', () => ({
  OrvexGlassSurface: () => null,
}));

function makeController(overrides: Partial<MediaServersController> = {}): MediaServersController {
  return {
    client: {} as never,
    openListClient: {} as never,
    webdavClient: {} as never,
    thunderClient: {} as never,
    ready: true,
    servers: [
      {
        id: 'emby-1',
        kind: 'emby',
        name: '客厅 Emby',
        baseUrl: 'http://192.168.1.20:8096',
        userId: 'u-1',
        username: 'alex',
        enabled: true,
        serverVersion: '4.8.10',
        accessToken: 'tok-1',
      },
    ],
    storageWarning: null,
    runtimeById: {
      'emby-1': {status: 'online', serverVersion: '4.8.10'},
    },
    viewsByServerId: {},
    resumeItems: [],
    testConnection: jest.fn(async () => ({
      serverName: '书房 Jellyfin',
      version: '10.9.11',
      detectedKind: 'jellyfin' as const,
    })),
    addOrUpdateServer: jest.fn(async input => ({
      id: 'jf-new',
      kind: input.kind,
      name: input.name || '书房 Jellyfin',
      baseUrl: input.baseUrl,
      userId: 'u-2',
      username: input.username,
      enabled: true,
      accessToken: 'tok-2',
    })),
    reauthorizeThunderServer: jest.fn(async () => undefined),
    toggleServerEnabled: jest.fn(async () => undefined),
    removeServer: jest.fn(async () => undefined),
    refreshAll: jest.fn(async () => undefined),
    listExploreOpenListBackends: jest.fn(async () => [
      {
        id: 'explore-ol-1',
        name: '探索 OpenList',
        kind: 'openlist' as const,
        baseUrl: 'https://pan.example.com:5244',
        username: 'admin',
        secret: 'pw-123',
        downloadDir: '/迅雷云盘',
        offlineTool: 'Thunder',
        transportMode: 'proxy' as const,
        enabled: true,
      },
    ]),
    resolveTreeResumeMedia: jest.fn(async () => null),
    beginPlaybackSession: jest.fn(),
    syncPlaybackEvent: jest.fn(),
    endPlaybackSession: jest.fn(),
    ...overrides,
  };
}

describe('MediaServerModal', () => {
  it('renders connected servers and supports testConnection + saving a new server', async () => {
    const controller = makeController();
    const onClose = jest.fn();
    let tree!: TestRenderer.ReactTestRenderer;

    await act(async () => {
      tree = TestRenderer.create(
        <MediaServerModal
          visible
          controller={controller}
          dark={false}
          foreground="#111"
          secondary="#555"
          accent="#36C"
          onClose={onClose}
        />,
      );
    });

    expect(
      tree.root.findAllByType(Text).some(node => String(node.props.children).includes('客厅 Emby')),
    ).toBe(true);

    act(() => {
      tree.root.findByProps({accessibilityLabel: '服务器地址'}).props.onChangeText('https://jf.example.com');
    });

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '测试服务器连接'}).props.onPress();
    });

    expect(controller.testConnection).toHaveBeenCalledWith('https://jf.example.com');
    expect(
      tree.root.findAllByType(Text).some(node => String(node.props.children).includes('书房 Jellyfin (10.9.11)')),
    ).toBe(true);

    act(() => {
      tree.root.findByProps({accessibilityLabel: '媒体服务器用户名'}).props.onChangeText('studio');
      tree.root.findByProps({accessibilityLabel: '媒体服务器密码'}).props.onChangeText('pw');
    });

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '保存并接入服务器'}).props.onPress();
    });

    expect(controller.addOrUpdateServer).toHaveBeenCalledWith(
      expect.objectContaining({
        kind: 'jellyfin',
        name: '书房 Jellyfin',
        baseUrl: 'https://jf.example.com',
        authMode: 'password',
        username: 'studio',
        password: 'pw',
      }),
    );

    act(() => tree.unmount());
  });

  it('supports switching to OpenList, importing from explore backend, and saving WebDAV', async () => {
    const controller = makeController({
      testConnection: jest.fn(async () => ({
        serverName: 'OpenList',
        version: 'OpenList',
        detectedKind: 'openlist' as const,
        offlineTools: ['Thunder', 'aria2'],
      })),
    });
    let tree!: TestRenderer.ReactTestRenderer;

    await act(async () => {
      tree = TestRenderer.create(
        <MediaServerModal
          visible
          controller={controller}
          dark={false}
          foreground="#111"
          secondary="#555"
          accent="#36C"
          onClose={jest.fn()}
        />,
      );
    });

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '从探索页 OpenList 导入'}).props.onPress();
    });

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '测试服务器连接'}).props.onPress();
    });

    expect(controller.testConnection).toHaveBeenCalledWith(
      expect.objectContaining({
        kind: 'openlist',
        baseUrl: 'https://pan.example.com:5244',
        rootPath: '/迅雷云盘',
      }),
    );

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '保存并接入服务器'}).props.onPress();
    });

    expect(controller.addOrUpdateServer).toHaveBeenCalledWith(
      expect.objectContaining({
        kind: 'openlist',
        name: '探索 OpenList',
        transportMode: 'proxy',
        offlineTool: 'Thunder',
      }),
    );

    act(() => tree.unmount());
  });

  it('supports direct Thunder login via WKWebView bridge and 1-tap refresh authorization', async () => {
    jest.spyOn(thunderAuthBridge, 'isThunderAuthSupported').mockReturnValue(true);
    const authSpy = jest.spyOn(thunderAuthBridge, 'authorizeThunder').mockResolvedValue({
      accessToken: 'acc-web',
      refreshToken: 'ref-web',
      tokenType: 'Bearer',
      captchaToken: 'cap-web',
      deviceId: 'dev-web',
      clientId: 'cli-web',
      userId: 'u-99',
      userAgent: thunderAuthBridge.DEFAULT_THUNDER_USER_AGENT,
      updatedAtMs: 123456,
    });
    const controller = makeController({
      servers: [
        {
          id: 'th-1',
          kind: 'thunder',
          name: '我的迅雷',
          baseUrl: 'https://api-pan.xunlei.com',
          enabled: true,
        },
      ],
      runtimeById: {'th-1': {status: 'online'}},
    });
    let tree!: TestRenderer.ReactTestRenderer;

    await act(async () => {
      tree = TestRenderer.create(
        <MediaServerModal
          visible
          controller={controller}
          dark={false}
          foreground="#111"
          secondary="#555"
          accent="#36C"
          onClose={jest.fn()}
        />,
      );
    });

    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '刷新授权 我的迅雷'}).props.onPress();
    });
    expect(controller.reauthorizeThunderServer).toHaveBeenCalledWith('th-1');

    act(() => {
      tree.root.findByProps({accessibilityLabel: '选择服务器类型 迅雷云盘'}).props.onPress();
    });
    await act(async () => {
      await tree.root.findByProps({accessibilityLabel: '扫码或网页登录迅雷云盘'}).props.onPress();
    });
    expect(authSpy).toHaveBeenCalledTimes(1);
    expect(controller.addOrUpdateServer).toHaveBeenCalledWith(
      expect.objectContaining({
        kind: 'thunder',
        baseUrl: 'https://api-pan.xunlei.com',
        authMode: 'token',
      }),
    );

    authSpy.mockRestore();
    act(() => tree.unmount());
  });
});
