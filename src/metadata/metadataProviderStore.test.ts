import AsyncStorage from '@react-native-async-storage/async-storage';

import {
  clearFallbackSecretStoreForTests,
} from '../settings/secureStore';
import {
  DOWNLOAD_BACKENDS_STORAGE_KEY,
  loadRemoteBackends,
  saveRemoteBackends,
} from '../downloads/remoteBackendStore';
import {
  DOWNLOAD_SOURCES_STORAGE_KEY,
  loadSearchSources,
  saveSearchSources,
} from '../downloads/searchSourceStore';
import {
  DEFAULT_TMDB_API_BASE_URL,
  DEFAULT_TMDB_IMAGE_BASE_URL,
  defaultMetadataProviderSettings,
  hasExternalRatingsCredentials,
  hasTmdbCredentials,
  loadMetadataProviderSettings,
  METADATA_PROVIDER_STORAGE_KEY,
  normalizeMetadataProviderSettings,
  saveMetadataProviderSettings,
  subscribeMetadataProviderSettings,
  summarizeMetadataProviderSettings,
  validateHttpsBaseUrl,
} from './metadataProviderStore';

describe('metadataProviderStore', () => {
  beforeEach(async () => {
    await AsyncStorage.clear();
    clearFallbackSecretStoreForTests();
  });

  it('validates HTTPS proxy URLs and rejects unsafe schemes or credentials', () => {
    expect(validateHttpsBaseUrl('https://tmdb.example.com/proxy/', DEFAULT_TMDB_API_BASE_URL)).toBe(
      'https://tmdb.example.com/proxy',
    );
    expect(validateHttpsBaseUrl('http://api.themoviedb.org', DEFAULT_TMDB_API_BASE_URL)).toBe(
      DEFAULT_TMDB_API_BASE_URL,
    );
    expect(validateHttpsBaseUrl('https://user:pass@tmdb.example.com', DEFAULT_TMDB_API_BASE_URL)).toBe(
      DEFAULT_TMDB_API_BASE_URL,
    );
    expect(validateHttpsBaseUrl('not-a-url', DEFAULT_TMDB_IMAGE_BASE_URL)).toBe(
      DEFAULT_TMDB_IMAGE_BASE_URL,
    );
  });

  it('normalizes secrets, persists settings, and notifies subscribers', async () => {
    const events: string[] = [];
    const unsubscribe = subscribeMetadataProviderSettings(next => {
      events.push(summarizeMetadataProviderSettings(next));
    });

    const initial = await loadMetadataProviderSettings();
    expect(initial).toEqual(defaultMetadataProviderSettings());
    expect(hasTmdbCredentials(initial)).toBe(false);
    expect(hasExternalRatingsCredentials(initial)).toBe(false);

    const saved = await saveMetadataProviderSettings({
      tmdbApiKey: '  my_tmdb_key\r\n ',
      tmdbApiBaseUrl: 'https://api-proxy.example.com/',
      mdblistApiKey: ' mdb_123 ',
    });

    expect(saved.tmdbApiKey).toBe('my_tmdb_key');
    expect(saved.tmdbApiBaseUrl).toBe('https://api-proxy.example.com');
    expect(saved.tmdbImageBaseUrl).toBe(DEFAULT_TMDB_IMAGE_BASE_URL);
    expect(hasTmdbCredentials(saved)).toBe(true);
    expect(hasExternalRatingsCredentials(saved)).toBe(true);
    expect(summarizeMetadataProviderSettings(saved)).toBe('TMDB + MDBList');
    expect(events).toEqual(['TMDB + MDBList']);

    unsubscribe();

    const reloaded = await loadMetadataProviderSettings();
    expect(reloaded).toEqual(saved);

    const rawStored = await AsyncStorage.getItem(METADATA_PROVIDER_STORAGE_KEY);
    expect(rawStored).not.toContain('my_tmdb_key');
    expect(rawStored).not.toContain('mdb_123');

    await AsyncStorage.setItem(METADATA_PROVIDER_STORAGE_KEY, '{corrupt');
    clearFallbackSecretStoreForTests();
    expect(await loadMetadataProviderSettings()).toEqual(defaultMetadataProviderSettings());
    expect(normalizeMetadataProviderSettings(null)).toEqual(defaultMetadataProviderSettings());

    // Legacy plaintext secrets migrate automatically into secure store and get stripped from AsyncStorage.
    await AsyncStorage.setItem(
      METADATA_PROVIDER_STORAGE_KEY,
      JSON.stringify({schemaVersion: 1, tmdbApiKey: 'legacy_tmdb', mdblistApiKey: 'legacy_mdb', omdbApiKey: ''}),
    );
    const migrated = await loadMetadataProviderSettings();
    expect(migrated.tmdbApiKey).toBe('legacy_tmdb');
    expect(migrated.mdblistApiKey).toBe('legacy_mdb');
    expect(await AsyncStorage.getItem(METADATA_PROVIDER_STORAGE_KEY)).not.toContain('legacy_tmdb');

    const futureSettings = JSON.stringify({schemaVersion: 2, tmdbApiKey: 'future'});
    await AsyncStorage.setItem(METADATA_PROVIDER_STORAGE_KEY, futureSettings);
    await expect(saveMetadataProviderSettings({tmdbApiKey: 'overwrite'})).rejects.toThrow('unsupported schema');
    expect(await AsyncStorage.getItem(METADATA_PROVIDER_STORAGE_KEY)).toBe(futureSettings);
  });

  it('strips secrets from AsyncStorage and migrates legacy plaintext in remoteBackendStore & searchSourceStore', async () => {
    await saveRemoteBackends([
      {id: 'b1', name: 'Aria', kind: 'aria2', baseUrl: 'https://nas.example.com/jsonrpc', secret: 'rpc_secret', enabled: true},
    ]);
    expect(await AsyncStorage.getItem(DOWNLOAD_BACKENDS_STORAGE_KEY)).not.toContain('rpc_secret');
    expect((await loadRemoteBackends())[0].secret).toBe('rpc_secret');

    clearFallbackSecretStoreForTests();
    await AsyncStorage.setItem(
      DOWNLOAD_BACKENDS_STORAGE_KEY,
      JSON.stringify([{id: 'b2', name: 'QB', kind: 'qbittorrent', baseUrl: 'https://qb.example.com', secret: 'legacy_pw', enabled: true}]),
    );
    expect((await loadRemoteBackends())[0].secret).toBe('legacy_pw');
    expect(await AsyncStorage.getItem(DOWNLOAD_BACKENDS_STORAGE_KEY)).not.toContain('legacy_pw');

    await saveSearchSources([
      {id: 's1', name: 'Torznab', protocol: 'torznab', urlTemplate: 'https://idx.example.com/api?q={query}', apiKey: 'tz_key', enabled: true},
    ]);
    expect(await AsyncStorage.getItem(DOWNLOAD_SOURCES_STORAGE_KEY)).not.toContain('tz_key');
    expect((await loadSearchSources()).find(s => s.id === 's1')?.apiKey).toBe('tz_key');
  });
});
