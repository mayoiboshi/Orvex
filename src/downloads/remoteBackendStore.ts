import AsyncStorage from '@react-native-async-storage/async-storage';

import {deleteSecret, getSecret, setSecret} from '../settings/secureStore';
import type {RemoteBackendConfig, RemoteBackendKind} from './downloadTypes';

export const DOWNLOAD_BACKENDS_STORAGE_KEY = '@orvex/download-backends/v1';
export const DOWNLOAD_DISPATCH_TARGET_STORAGE_KEY = '@orvex/download-dispatch-target/v1';
let writes: Promise<void> = Promise.resolve();

export async function loadSelectedDispatchTarget(): Promise<string> {
  try {
    const raw = await AsyncStorage.getItem(DOWNLOAD_DISPATCH_TARGET_STORAGE_KEY);
    const trimmed = raw?.trim();
    return trimmed ? trimmed : 'local';
  } catch {
    return 'local';
  }
}

export async function saveSelectedDispatchTarget(targetId: string): Promise<void> {
  const clean = targetId.trim() || 'local';
  await AsyncStorage.setItem(DOWNLOAD_DISPATCH_TARGET_STORAGE_KEY, clean);
}

function backendSecretKey(id: string): string {
  return `download.backend.secret.${id}`;
}

function stripBackendSecret(backend: RemoteBackendConfig): RemoteBackendConfig {
  const copy = {...backend};
  delete copy.secret;
  return copy;
}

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
  const offlineTool =
    kind === 'openlist' && typeof obj.offlineTool === 'string' && obj.offlineTool.trim()
      ? obj.offlineTool.trim().slice(0, 64)
      : undefined;
  const transportMode =
    kind === 'openlist' && (obj.transportMode === 'proxy' || obj.transportMode === 'direct')
      ? obj.transportMode
      : undefined;
  return {
    id,
    name: name.slice(0, 64),
    kind,
    baseUrl,
    enabled: obj.enabled !== false,
    ...(username ? {username} : {}),
    ...(secret ? {secret} : {}),
    ...(downloadDir ? {downloadDir} : {}),
    ...(offlineTool ? {offlineTool} : {}),
    ...(transportMode ? {transportMode} : {}),
  };
}

export async function loadRemoteBackends(): Promise<RemoteBackendConfig[]> {
  await writes.catch(() => undefined);
  let valid: RemoteBackendConfig[] = [];
  try {
    const raw = await AsyncStorage.getItem(DOWNLOAD_BACKENDS_STORAGE_KEY);
    if (!raw) return [];
    const parsed = JSON.parse(raw);
    if (!Array.isArray(parsed)) return [];
    valid = parsed.map(validateRemoteBackend).filter((b): b is RemoteBackendConfig => b !== null);
  } catch {
    return [];
  }

  const hasPlaintextSecrets = valid.some(b => Boolean(b.secret));
  if (hasPlaintextSecrets) {
    const migrate = writes.catch(() => undefined).then(async () => {
      await Promise.all(
        valid
          .filter(b => Boolean(b.secret))
          .map(b => setSecret(backendSecretKey(b.id), b.secret!)),
      );
      await AsyncStorage.setItem(
        DOWNLOAD_BACKENDS_STORAGE_KEY,
        JSON.stringify(valid.map(stripBackendSecret)),
      );
    });
    writes = migrate;
    await migrate;
  }

  return Promise.all(
    valid.map(async b => {
      const stored = await getSecret(backendSecretKey(b.id));
      const secret = stored ?? b.secret;
      return secret ? {...b, secret} : stripBackendSecret(b);
    }),
  );
}

export async function saveRemoteBackends(backends: RemoteBackendConfig[]): Promise<RemoteBackendConfig[]> {
  const valid = backends.map(validateRemoteBackend).filter((b): b is RemoteBackendConfig => b !== null);
  const write = writes.catch(() => undefined).then(async () => {
    const rawPrev = await AsyncStorage.getItem(DOWNLOAD_BACKENDS_STORAGE_KEY);
    let prevIds: string[] = [];
    if (rawPrev) {
      try {
        const parsed = JSON.parse(rawPrev);
        if (Array.isArray(parsed)) {
          prevIds = parsed
            .map(validateRemoteBackend)
            .filter((b): b is RemoteBackendConfig => b !== null)
            .map(b => b.id);
        }
      } catch {
        prevIds = [];
      }
    }
    const nextIds = new Set(valid.map(b => b.id));
    await Promise.all([
      ...prevIds.filter(id => !nextIds.has(id)).map(id => deleteSecret(backendSecretKey(id))),
      ...valid.map(b => (b.secret ? setSecret(backendSecretKey(b.id), b.secret) : deleteSecret(backendSecretKey(b.id)))),
    ]);
    await AsyncStorage.setItem(
      DOWNLOAD_BACKENDS_STORAGE_KEY,
      JSON.stringify(valid.map(stripBackendSecret)),
    );
  });
  writes = write;
  await write;
  return valid;
}
