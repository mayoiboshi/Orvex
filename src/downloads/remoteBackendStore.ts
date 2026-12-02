import AsyncStorage from '@react-native-async-storage/async-storage';

import type {RemoteBackendConfig, RemoteBackendKind} from './downloadTypes';

export const DOWNLOAD_BACKENDS_STORAGE_KEY = '@orvex/download-backends/v1';

export function isValidBackendBaseUrl(raw: string): boolean {
  const trimmed = raw.trim();
  if (!trimmed || trimmed.length > 1024) return false;
  try {
    const parsed = new URL(trimmed);
    return parsed.protocol === 'http:' || parsed.protocol === 'https:';
  } catch {
    return false;
  }
}

export function validateRemoteBackend(raw: unknown): RemoteBackendConfig | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const obj = raw as Record<string, unknown>;
  const id = typeof obj.id === 'string' ? obj.id.trim() : '';
  const name = typeof obj.name === 'string' ? obj.name.trim() : '';
  const kind = obj.kind as RemoteBackendKind;
  const baseUrl = typeof obj.baseUrl === 'string' ? obj.baseUrl.trim().replace(/\/+$/, '') : '';
  if (!id || !name || !['aria2', 'qbittorrent', 'openlist'].includes(kind)) return null;
  if (!isValidBackendBaseUrl(baseUrl)) return null;
  const username = typeof obj.username === 'string' && obj.username.trim() ? obj.username.trim() : undefined;
  const secret = typeof obj.secret === 'string' && obj.secret.trim() ? obj.secret.trim() : undefined;
  const downloadDir = typeof obj.downloadDir === 'string' && obj.downloadDir.trim() ? obj.downloadDir.trim() : undefined;
  return {
    id,
    name: name.slice(0, 64),
    kind,
    baseUrl,
    enabled: obj.enabled !== false,
    ...(username ? {username} : {}),
    ...(secret ? {secret} : {}),
    ...(downloadDir ? {downloadDir} : {}),
  };
}

export async function loadRemoteBackends(): Promise<RemoteBackendConfig[]> {
  try {
    const raw = await AsyncStorage.getItem(DOWNLOAD_BACKENDS_STORAGE_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    return parsed.map(validateRemoteBackend).filter((b): b is RemoteBackendConfig => b !== null);
  } catch {
    return [];
  }
}

export async function saveRemoteBackends(backends: RemoteBackendConfig[]): Promise<RemoteBackendConfig[]> {
  const valid = backends.map(validateRemoteBackend).filter((b): b is RemoteBackendConfig => b !== null);
  await AsyncStorage.setItem(DOWNLOAD_BACKENDS_STORAGE_KEY, JSON.stringify(valid));
  return valid;
}
