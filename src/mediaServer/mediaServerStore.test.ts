import AsyncStorage from '@react-native-async-storage/async-storage';
import {clearFallbackSecretStoreForTests, getSecret} from '../settings/secureStore';
import {
  MEDIA_SERVERS_STORAGE_KEY,
  loadMediaServers,
  loadMediaServersWithStatus,
  normalizeMediaServerBaseUrl,
  saveMediaServers,
  validateMediaServerConfig,
} from './mediaServerStore';
import type {MediaServerConfig} from './mediaServerTypes';

describe('mediaServerStore', () => {
  beforeEach(async () => {
    await AsyncStorage.clear();
    clearFallbackSecretStoreForTests();
  });

  it('normalizes valid http/https URLs and rejects embedded credentials or non-http protocols', () => {
    expect(normalizeMediaServerBaseUrl('http://192.168.1.20:8096///')).toBe('http://192.168.1.20:8096');
    expect(normalizeMediaServerBaseUrl('https://emby.example.com/')).toBe('https://emby.example.com');
    expect(normalizeMediaServerBaseUrl('ftp://nas.local')).toBeNull();
    expect(normalizeMediaServerBaseUrl('https://user:pass@nas.local')).toBeNull();
    expect(normalizeMediaServerBaseUrl('not-a-url')).toBeNull();
  });

  it('isolates access tokens into Keychain and never stores plaintext tokens in AsyncStorage', async () => {
    const server: MediaServerConfig = {
      id: 'emby-1',
      kind: 'emby',
      name: '客厅 Emby',
      baseUrl: 'http://192.168.1.20:8096',
      userId: 'u-1',
      username: 'alex',
      enabled: true,
      serverVersion: '4.8.10',
      accessToken: 'secret-token-xyz',
    };

    await saveMediaServers([server]);

    const rawStored = await AsyncStorage.getItem(MEDIA_SERVERS_STORAGE_KEY);
    expect(rawStored).toBeTruthy();
    expect(rawStored).not.toContain('secret-token-xyz');
    expect(await getSecret('mediaServer.token.emby-1')).toBe('secret-token-xyz');

    const loaded = await loadMediaServers();
    expect(loaded).toEqual([server]);
  });

  it('migrates legacy plaintext AsyncStorage tokens into Keychain and cleans deleted server secrets', async () => {
    await AsyncStorage.setItem(
      MEDIA_SERVERS_STORAGE_KEY,
      JSON.stringify({
        schemaVersion: 1,
        servers: [
          {
            id: 'jf-legacy',
            kind: 'jellyfin',
            name: 'Legacy JF',
            baseUrl: 'https://jf.example.com',
            userId: 'u-2',
            enabled: true,
            accessToken: 'legacy-token-123',
          },
        ],
      }),
    );

    const hydrated = await loadMediaServers();
    expect(hydrated[0].accessToken).toBe('legacy-token-123');
    expect(await AsyncStorage.getItem(MEDIA_SERVERS_STORAGE_KEY)).not.toContain('legacy-token-123');
    expect(await getSecret('mediaServer.token.jf-legacy')).toBe('legacy-token-123');

    await saveMediaServers([]);
    expect(await getSecret('mediaServer.token.jf-legacy')).toBeNull();
  });

  it('protects corrupt or unsupported schema storage from being overwritten', async () => {
    await AsyncStorage.setItem(
      MEDIA_SERVERS_STORAGE_KEY,
      JSON.stringify({schemaVersion: 99, servers: []}),
    );

    const status = await loadMediaServersWithStatus();
    expect(status.servers).toEqual([]);
    expect(status.storageWarning?.kind).toBe('unsupportedSchema');

    await expect(saveMediaServers([])).rejects.toThrow();
    expect(JSON.parse((await AsyncStorage.getItem(MEDIA_SERVERS_STORAGE_KEY))!)).toEqual({
      schemaVersion: 99,
      servers: [],
    });

    expect(validateMediaServerConfig({id: 'x', kind: 'plex', name: 'Bad', baseUrl: 'http://a'})).toBeNull();
  });

  it('validates and persists openlist and webdav configs with Keychain secret isolation', async () => {
    const openlistServer: MediaServerConfig = {
      id: 'ol-1',
      kind: 'openlist',
      name: '家庭 OpenList',
      baseUrl: 'https://alist.example.com',
      username: 'orvex',
      accessToken: 'ol-secret',
      rootPath: '/迅雷云盘',
      transportMode: 'proxy',
      offlineTool: 'Thunder',
      authMode: 'password',
      enabled: true,
    };
    const webdavServer: MediaServerConfig = {
      id: 'wd-1',
      kind: 'webdav',
      name: 'NAS WebDAV',
      baseUrl: 'http://192.168.1.30:5005/dav',
      username: 'media',
      accessToken: 'wd-secret',
      rootPath: '/Anime',
      enabled: true,
    };

    const thunderServer: MediaServerConfig = {
      id: 'th-1',
      kind: 'thunder',
      name: '迅雷云盘',
      baseUrl: 'https://api-pan.xunlei.com',
      userId: 'u-thunder',
      accessToken: '{"accessToken":"tok-thunder"}',
      rootPath: '/',
      enabled: true,
    };

    await saveMediaServers([openlistServer, webdavServer, thunderServer]);
    const raw = await AsyncStorage.getItem(MEDIA_SERVERS_STORAGE_KEY);
    expect(raw).not.toContain('ol-secret');
    expect(raw).not.toContain('wd-secret');
    expect(raw).not.toContain('tok-thunder');

    const loaded = await loadMediaServers();
    expect(loaded).toEqual([openlistServer, webdavServer, thunderServer]);
  });
});
