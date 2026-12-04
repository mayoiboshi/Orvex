import AsyncStorage from '@react-native-async-storage/async-storage';

export const METADATA_PROVIDER_STORAGE_KEY = '@orvex/metadata/providers/v1';
export const DEFAULT_TMDB_API_BASE_URL = 'https://api.themoviedb.org';
export const DEFAULT_TMDB_IMAGE_BASE_URL = 'https://image.tmdb.org';

export type MetadataProviderSettingsV1 = {
  schemaVersion: 1;
  tmdbApiKey: string;
  tmdbApiBaseUrl: string;
  tmdbImageBaseUrl: string;
  mdblistApiKey: string;
  omdbApiKey: string;
};

let writes: Promise<void> = Promise.resolve();
const listeners = new Set<(settings: MetadataProviderSettingsV1) => void>();

export const defaultMetadataProviderSettings = (): MetadataProviderSettingsV1 => ({
  schemaVersion: 1,
  tmdbApiKey: '',
  tmdbApiBaseUrl: DEFAULT_TMDB_API_BASE_URL,
  tmdbImageBaseUrl: DEFAULT_TMDB_IMAGE_BASE_URL,
  mdblistApiKey: '',
  omdbApiKey: '',
});

/** Allow only HTTPS origins without credentials or query/fragment noise. */
export function validateHttpsBaseUrl(value: string, fallback: string): string {
  const trimmed = value.trim().replace(/\/+$/, '');
  if (!trimmed) return fallback;
  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol !== 'https:' || !parsed.hostname || parsed.username || parsed.password) {
      return fallback;
    }
    const cleanPath = parsed.pathname === '/' ? '' : parsed.pathname.replace(/\/+$/, '');
    return `${parsed.origin}${cleanPath}`;
  } catch {
    return fallback;
  }
}

function cleanSecret(value: unknown, maxLength = 512): string {
  if (typeof value !== 'string') return '';
  return value.replace(/[\r\n]/g, '').trim().slice(0, maxLength);
}

export function normalizeMetadataProviderSettings(value: unknown): MetadataProviderSettingsV1 {
  const defaults = defaultMetadataProviderSettings();
  if (typeof value !== 'object' || value === null || Array.isArray(value)) {
    return defaults;
  }
  const raw = value as Record<string, unknown>;
  return {
    schemaVersion: 1,
    tmdbApiKey: cleanSecret(raw.tmdbApiKey, 1024),
    tmdbApiBaseUrl: validateHttpsBaseUrl(
      typeof raw.tmdbApiBaseUrl === 'string' ? raw.tmdbApiBaseUrl : '',
      DEFAULT_TMDB_API_BASE_URL,
    ),
    tmdbImageBaseUrl: validateHttpsBaseUrl(
      typeof raw.tmdbImageBaseUrl === 'string' ? raw.tmdbImageBaseUrl : '',
      DEFAULT_TMDB_IMAGE_BASE_URL,
    ),
    mdblistApiKey: cleanSecret(raw.mdblistApiKey, 512),
    omdbApiKey: cleanSecret(raw.omdbApiKey, 512),
  };
}

export function hasTmdbCredentials(settings: MetadataProviderSettingsV1): boolean {
  return settings.tmdbApiKey.trim().length > 0;
}

export function hasExternalRatingsCredentials(settings: MetadataProviderSettingsV1): boolean {
  return settings.mdblistApiKey.trim().length > 0 || settings.omdbApiKey.trim().length > 0;
}

export function summarizeMetadataProviderSettings(settings: MetadataProviderSettingsV1): string {
  const active: string[] = [];
  if (hasTmdbCredentials(settings)) active.push('TMDB');
  if (settings.mdblistApiKey.trim()) active.push('MDBList');
  if (settings.omdbApiKey.trim()) active.push('OMDb');
  return active.length > 0 ? active.join(' + ') : '未配置';
}

export function subscribeMetadataProviderSettings(
  listener: (settings: MetadataProviderSettingsV1) => void,
): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

export async function loadMetadataProviderSettings(): Promise<MetadataProviderSettingsV1> {
  await writes.catch(() => undefined);
  const raw = await AsyncStorage.getItem(METADATA_PROVIDER_STORAGE_KEY);
  if (raw === null) return defaultMetadataProviderSettings();
  try {
    return normalizeMetadataProviderSettings(JSON.parse(raw) as unknown);
  } catch {
    return defaultMetadataProviderSettings();
  }
}

export async function saveMetadataProviderSettings(
  next: Partial<MetadataProviderSettingsV1>,
): Promise<MetadataProviderSettingsV1> {
  let saved: MetadataProviderSettingsV1 | null = null;
  const write = writes.catch(() => undefined).then(async () => {
    const raw = await AsyncStorage.getItem(METADATA_PROVIDER_STORAGE_KEY);
    let current = defaultMetadataProviderSettings();
    if (raw !== null) {
      let existing: unknown;
      try {
        existing = JSON.parse(raw) as unknown;
      } catch {
        existing = null;
      }
      if (typeof existing === 'object' && existing !== null && !Array.isArray(existing)) {
        const version = (existing as Record<string, unknown>).schemaVersion;
        if (version !== undefined && version !== 1) {
          throw new Error('Metadata provider settings use an unsupported schema; refusing to overwrite it.');
        }
      }
      if (existing !== null) {
        current = normalizeMetadataProviderSettings(existing);
      }
    }
    const merged = normalizeMetadataProviderSettings({
      ...current,
      ...next,
      schemaVersion: 1,
    });
    await AsyncStorage.setItem(METADATA_PROVIDER_STORAGE_KEY, JSON.stringify(merged));
    saved = merged;
  });
  writes = write;
  await write;
  if (saved === null) {
    throw new Error('数据源配置未能完成保存。');
  }
  for (const listener of listeners) {
    listener(saved);
  }
  return saved;
}
