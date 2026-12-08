import AsyncStorage from '@react-native-async-storage/async-storage';

import {deleteSecret, getSecret, setSecret} from '../settings/secureStore';
import type {
  MediaServerConfig,
  MediaServerKind,
  MediaServerStorageWarning,
  OpenListTransportMode,
} from './mediaServerTypes';

export const MEDIA_SERVERS_STORAGE_KEY = '@orvex/media-servers/v1';
const SUPPORTED_SCHEMA_VERSION = 1;
let writes: Promise<void> = Promise.resolve();

/** Keychain account key for a remote media server secret/token. */
export function mediaServerTokenKey(id: string): string {
  return `mediaServer.token.${id}`;
}

function stripServerToken(server: MediaServerConfig): MediaServerConfig {
  const copy = {...server};
  delete copy.accessToken;
  return copy;
}

/** Normalize a remote tree root path (leading `/`, collapsed slashes, no `..` traversal). */
export function normalizeMediaServerRootPath(raw?: string): string | undefined {
  if (typeof raw !== 'string') return undefined;
  const trimmed = raw.trim();
  if (!trimmed) return undefined;
  const segments = trimmed
    .replace(/\\/g, '/')
    .split('/')
    .filter(seg => seg.length > 0 && seg !== '.' && seg !== '..');
  return segments.length === 0 ? '/' : `/${segments.join('/')}`;
}

/** Validate and normalize a remote media server base URL (http/https only, no embedded credentials). */
export function normalizeMediaServerBaseUrl(raw: string): string | null {
  const trimmed = raw.trim().replace(/\/+$/, '');
  if (!trimmed || trimmed.length > 1024) return null;
  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol !== 'http:' && parsed.protocol !== 'https:') return null;
    if (parsed.username || parsed.password) return null;
    return trimmed;
  } catch {
    return null;
  }
}

export function validateMediaServerConfig(raw: unknown): MediaServerConfig | null {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return null;
  const obj = raw as Record<string, unknown>;
  const id = typeof obj.id === 'string' ? obj.id.trim() : '';
  const kind = obj.kind as MediaServerKind;
  const name = typeof obj.name === 'string' ? obj.name.trim() : '';
  const baseUrl = typeof obj.baseUrl === 'string' ? normalizeMediaServerBaseUrl(obj.baseUrl) : null;
  if (
    !id ||
    !name ||
    (kind !== 'emby' &&
      kind !== 'jellyfin' &&
      kind !== 'openlist' &&
      kind !== 'webdav' &&
      kind !== 'thunder') ||
    !baseUrl
  ) {
    return null;
  }
  const userId = typeof obj.userId === 'string' && obj.userId.trim() ? obj.userId.trim() : undefined;
  const username = typeof obj.username === 'string' && obj.username.trim() ? obj.username.trim() : undefined;
  const serverVersion =
    typeof obj.serverVersion === 'string' && obj.serverVersion.trim() ? obj.serverVersion.trim() : undefined;
  const accessToken =
    typeof obj.accessToken === 'string' && obj.accessToken.trim() ? obj.accessToken.trim() : undefined;
  const rootPath = normalizeMediaServerRootPath(
    typeof obj.rootPath === 'string' ? obj.rootPath : undefined,
  );
  const transportMode: OpenListTransportMode | undefined =
    kind === 'openlist'
      ? obj.transportMode === 'direct'
        ? 'direct'
        : 'proxy'
      : undefined;
  const offlineTool =
    kind === 'openlist' && typeof obj.offlineTool === 'string' && obj.offlineTool.trim()
      ? obj.offlineTool.trim().slice(0, 64)
      : undefined;
  const authMode: 'password' | 'token' | undefined =
    kind === 'openlist'
      ? obj.authMode === 'token' || obj.authMode === 'password'
        ? obj.authMode
        : undefined
      : undefined;

  return {
    id,
    kind,
    name: name.slice(0, 64),
    baseUrl,
    enabled: obj.enabled !== false,
    ...(userId ? {userId} : {}),
    ...(username ? {username} : {}),
    ...(serverVersion ? {serverVersion} : {}),
    ...(accessToken ? {accessToken} : {}),
    ...(rootPath ? {rootPath} : {}),
    ...(transportMode ? {transportMode} : {}),
    ...(offlineTool ? {offlineTool} : {}),
    ...(authMode ? {authMode} : {}),
  };
}

function parseStoredPayload(
  raw: string,
): {servers: MediaServerConfig[]; storageWarning: MediaServerStorageWarning} {
  let parsed: unknown;
  try {
    parsed = JSON.parse(raw);
  } catch {
    return {
      servers: [],
      storageWarning: {kind: 'corrupt', message: '媒体服务器配置数据损坏，已拒绝覆盖原存储。'},
    };
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    return {
      servers: [],
      storageWarning: {kind: 'corrupt', message: '媒体服务器配置格式异常，已保护原存储。'},
    };
  }
  const record = parsed as Record<string, unknown>;
  if (record.schemaVersion !== SUPPORTED_SCHEMA_VERSION) {
    return {
      servers: [],
      storageWarning: {kind: 'unsupportedSchema', message: '检测到更新版本的媒体服务器配置结构，请升级应用后再修改。'},
    };
  }
  if (!Array.isArray(record.servers)) {
    return {
      servers: [],
      storageWarning: {kind: 'corrupt', message: '媒体服务器列表字段无效，已保护原存储。'},
    };
  }
  const servers = record.servers
    .map(validateMediaServerConfig)
    .filter((item): item is MediaServerConfig => item !== null);
  return {servers, storageWarning: null};
}

/**
 * Load media servers and hydrate `accessToken` exclusively from iOS Keychain (`OrvexSecureStore`).
 * Any legacy plaintext token found inside AsyncStorage is migrated to Keychain and scrubbed.
 */
export async function loadMediaServersWithStatus(): Promise<{
  servers: MediaServerConfig[];
  storageWarning: MediaServerStorageWarning;
}> {
  await writes.catch(() => undefined);
  const raw = await AsyncStorage.getItem(MEDIA_SERVERS_STORAGE_KEY);
  if (!raw) return {servers: [], storageWarning: null};

  const {servers, storageWarning} = parseStoredPayload(raw);
  if (storageWarning) return {servers, storageWarning};

  const hasPlaintextToken = servers.some(server => Boolean(server.accessToken));
  if (hasPlaintextToken) {
    const migrate = writes.catch(() => undefined).then(async () => {
      await Promise.all(
        servers
          .filter(server => Boolean(server.accessToken))
          .map(server => setSecret(mediaServerTokenKey(server.id), server.accessToken!)),
      );
      await AsyncStorage.setItem(
        MEDIA_SERVERS_STORAGE_KEY,
        JSON.stringify({
          schemaVersion: SUPPORTED_SCHEMA_VERSION,
          servers: servers.map(stripServerToken),
        }),
      );
    });
    writes = migrate;
    await migrate;
  }

  const hydrated = await Promise.all(
    servers.map(async server => {
      const token = await getSecret(mediaServerTokenKey(server.id));
      const resolved = token ?? server.accessToken;
      return resolved ? {...server, accessToken: resolved} : stripServerToken(server);
    }),
  );
  return {servers: hydrated, storageWarning: null};
}

export async function loadMediaServers(): Promise<MediaServerConfig[]> {
  const result = await loadMediaServersWithStatus();
  return result.servers;
}

/**
 * Save sanitized media servers to AsyncStorage while persisting access tokens in iOS Keychain.
 * Refuses to overwrite existing storage if `MEDIA_SERVERS_STORAGE_KEY` holds an unsupported/corrupt payload.
 */
export async function saveMediaServers(servers: MediaServerConfig[]): Promise<MediaServerConfig[]> {
  const valid = servers
    .map(validateMediaServerConfig)
    .filter((item): item is MediaServerConfig => item !== null);

  const write = writes.catch(() => undefined).then(async () => {
    const rawPrev = await AsyncStorage.getItem(MEDIA_SERVERS_STORAGE_KEY);
    let prevIds: string[] = [];
    if (rawPrev) {
      const prev = parseStoredPayload(rawPrev);
      if (prev.storageWarning) {
        throw new Error(prev.storageWarning.message);
      }
      prevIds = prev.servers.map(server => server.id);
    }

    const nextIds = new Set(valid.map(server => server.id));
    await Promise.all([
      ...prevIds.filter(id => !nextIds.has(id)).map(id => deleteSecret(mediaServerTokenKey(id))),
      ...valid.map(server =>
        server.accessToken
          ? setSecret(mediaServerTokenKey(server.id), server.accessToken)
          : deleteSecret(mediaServerTokenKey(server.id)),
      ),
    ]);
    await AsyncStorage.setItem(
      MEDIA_SERVERS_STORAGE_KEY,
      JSON.stringify({
        schemaVersion: SUPPORTED_SCHEMA_VERSION,
        servers: valid.map(stripServerToken),
      }),
    );
  });
  writes = write;
  await write;
  return valid;
}
