import React from 'react';
import TestRenderer, {act} from 'react-test-renderer';
import {Text} from 'react-native';
import {MediaServerModal} from './MediaServerModal';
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
    toggleServerEnabled: jest.fn(async () => undefined),
    removeServer: jest.fn(async () => undefined),
    refreshAll: jest.fn(async () => undefined),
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
});
