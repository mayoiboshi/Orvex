import AsyncStorage from '@react-native-async-storage/async-storage';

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

    await AsyncStorage.setItem(METADATA_PROVIDER_STORAGE_KEY, '{corrupt');
    expect(await loadMetadataProviderSettings()).toEqual(defaultMetadataProviderSettings());
    expect(normalizeMetadataProviderSettings(null)).toEqual(defaultMetadataProviderSettings());

    const futureSettings = JSON.stringify({schemaVersion: 2, tmdbApiKey: 'future'});
    await AsyncStorage.setItem(METADATA_PROVIDER_STORAGE_KEY, futureSettings);
    await expect(saveMetadataProviderSettings({tmdbApiKey: 'overwrite'})).rejects.toThrow('unsupported schema');
    expect(await AsyncStorage.getItem(METADATA_PROVIDER_STORAGE_KEY)).toBe(futureSettings);
  });
});
