import {useCallback, useEffect, useMemo, useRef, useState} from 'react';

import type {RemoteBackendConfig} from '../downloads/downloadTypes';
import {loadRemoteBackends} from '../downloads/remoteBackendStore';
import type {ImportedMedia} from '../media/libraryState';
import type {PlaybackEvent} from '../native/OrvexVLCPlayer';
import {EmbyJellyfinClient, MediaServerApiError} from './embyJellyfinClient';
import {
  loadMediaServersWithStatus,
  normalizeMediaServerBaseUrl,
  normalizeMediaServerRootPath,
  saveMediaServers,
} from './mediaServerStore';
import {
  isTreeMediaServerKind,
  type MediaServerConfig,
  type MediaServerKind,
  type MediaServerRuntimeState,
  type MediaServerStorageWarning,
  type OpenListTransportMode,
  type RemoteLibraryView,
  type RemoteMediaItem,
} from './mediaServerTypes';
import {OpenListMediaClient} from './openListMediaClient';
import {
  isContinuingRemoteHistory,
  loadRemotePlaybackHistory,
  remoteHistoryEntryToResumeItem,
  removeRemotePlaybackHistoryForServer,
} from './remotePlaybackHistoryStore';
import {
  RemotePlaybackSyncController,
  remoteTreeEntryToImportedMedia,
} from './remotePlaybackSync';
import {parentRemoteTreePath} from './remoteTreeMediaUtils';
import {authorizeThunder} from './thunderAuthBridge';
import {
  parseThunderCredentials,
  serializeThunderCredentials,
  THUNDER_API_BASE,
  ThunderClient,
} from './thunderClient';
import {WebdavClient} from './webdavClient';

export type SaveMediaServerInput = {
  id?: string;
  kind: MediaServerKind;
  name: string;
  baseUrl: string;
  authMode: 'password' | 'apiKey' | 'token';
  username?: string;
  password?: string;
  apiKey?: string;
  userId?: string;
  rootPath?: string;
  transportMode?: OpenListTransportMode;
  offlineTool?: string;
};

export type TestMediaServerInput =
  | string
  | {
      kind: MediaServerKind;
      baseUrl: string;
      username?: string;
      password?: string;
      apiKey?: string;
      authMode?: 'password' | 'apiKey' | 'token';
      rootPath?: string;
    };

export type TestMediaServerResult = {
  serverName: string;
  version?: string;
  detectedKind?: MediaServerKind;
  offlineTools?: string[];
};

function makeServerId(kind: MediaServerKind): string {
  return `${kind}-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 7)}`;
}

export function useMediaServers(clientArg?: EmbyJellyfinClient) {
  const client = useMemo(() => clientArg ?? new EmbyJellyfinClient(), [clientArg]);
  const openListClient = useMemo(() => new OpenListMediaClient(), []);
  const webdavClient = useMemo(() => new WebdavClient(), []);
  const [ready, setReady] = useState(false);
  const [servers, setServers] = useState<MediaServerConfig[]>([]);
  const [storageWarning, setStorageWarning] = useState<MediaServerStorageWarning>(null);
  const [runtimeById, setRuntimeById] = useState<Record<string, MediaServerRuntimeState>>({});
  const [viewsByServerId, setViewsByServerId] = useState<Record<string, RemoteLibraryView[]>>({});
  const [resumeItems, setResumeItems] = useState<RemoteMediaItem[]>([]);
  const mountedRef = useRef(true);
  const thunderClient = useMemo(
    () =>
      new ThunderClient({
        onCredentialsUpdated: (serverId, serialized) => {
          if (!mountedRef.current) return;
          setServers(prev =>
            prev.map(s => (s.id === serverId ? {...s, accessToken: serialized} : s)),
          );
        },
      }),
    [],
  );
  const syncControllerRef = useRef<AbortController | null>(null);
  const serversRef = useRef<MediaServerConfig[]>([]);
  serversRef.current = servers;
  const syncServersRef = useRef<(target: MediaServerConfig[]) => Promise<void>>(async () => {});

  useEffect(() => {
    mountedRef.current = true;
    return () => {
      mountedRef.current = false;
      syncControllerRef.current?.abort();
    };
  }, []);

  const syncServers = useCallback(
    async (targetServers: MediaServerConfig[]) => {
      syncControllerRef.current?.abort();
      const controller = new AbortController();
      syncControllerRef.current = controller;

      const enabledServers = targetServers.filter(server => server.enabled);
      if (enabledServers.length === 0) {
        if (mountedRef.current) {
          setViewsByServerId({});
          setResumeItems([]);
        }
        return;
      }

      if (mountedRef.current) {
        setRuntimeById(prev => {
          const next = {...prev};
          for (const server of enabledServers) {
            next[server.id] = {...next[server.id], status: 'syncing'};
          }
          return next;
        });
      }

      const nextViews: Record<string, RemoteLibraryView[]> = {};
      const allResume: RemoteMediaItem[] = [];

      await Promise.all([
        ...enabledServers.map(async server => {
          try {
            if (server.kind === 'openlist') {
              await openListClient.testConnection(server, controller.signal);
            } else if (server.kind === 'webdav') {
              await webdavClient.testConnection(server, controller.signal);
            } else if (server.kind === 'thunder') {
              await thunderClient.testConnection(server, controller.signal);
            } else {
              const [views, resume] = await Promise.all([
                client.getViews(server, controller.signal),
                client.getResumeItems(server, 16, controller.signal),
              ]);
              if (controller.signal.aborted || !mountedRef.current) return;
              nextViews[server.id] = views;
              allResume.push(...resume);
            }
            if (controller.signal.aborted || !mountedRef.current) return;
            setRuntimeById(prev => ({
              ...prev,
              [server.id]: {
                status: 'online',
                lastSyncedAtMs: Date.now(),
                serverVersion: server.serverVersion,
              },
            }));
          } catch (error) {
            if (controller.signal.aborted || !mountedRef.current) return;
            const unauthorized =
              error instanceof MediaServerApiError && error.kind === 'unauthorized';
            setRuntimeById(prev => ({
              ...prev,
              [server.id]: {
                status: unauthorized ? 'unauthorized' : 'offline',
                error: error instanceof Error ? error.message : '连接媒体服务器失败。',
                serverVersion: server.serverVersion,
              },
            }));
          }
        }),
        loadRemotePlaybackHistory()
          .then(entries => {
            if (controller.signal.aborted) return;
            const enabledById = new Map(enabledServers.map(s => [s.id, s]));
            for (const entry of entries) {
              const owner = enabledById.get(entry.serverId);
              if (!owner || !isTreeMediaServerKind(owner.kind)) continue;
              if (!isContinuingRemoteHistory(entry)) continue;
              allResume.push(remoteHistoryEntryToResumeItem(entry, owner));
            }
          })
          .catch(() => undefined),
      ]);

      if (controller.signal.aborted || !mountedRef.current) return;
      allResume.sort((a, b) => (b.lastPlayedAtMs ?? 0) - (a.lastPlayedAtMs ?? 0));
      setViewsByServerId(nextViews);
      setResumeItems(allResume);
    },
    [client, openListClient, thunderClient, webdavClient],
  );

  useEffect(() => {
    let active = true;
    loadMediaServersWithStatus()
      .then(async result => {
        if (!active || !mountedRef.current) return;
        setServers(result.servers);
        setStorageWarning(result.storageWarning);
        setReady(true);
        if (!result.storageWarning) {
          await syncServers(result.servers);
        }
      })
      .catch(() => {
        if (!active || !mountedRef.current) return;
        setReady(true);
      });
    return () => {
      active = false;
    };
  }, [syncServers]);

  const testConnection = useCallback(
    async (input: TestMediaServerInput): Promise<TestMediaServerResult> => {
      if (typeof input === 'string') {
        const normalized = normalizeMediaServerBaseUrl(input);
        if (!normalized) {
          throw new Error('请输入有效的 http:// 或 https:// 服务器地址。');
        }
        return client.getPublicInfo(normalized);
      }
      if (input.kind === 'thunder') {
        const thunderBase = normalizeMediaServerBaseUrl(input.baseUrl) ?? THUNDER_API_BASE;
        const res = await thunderClient.testConnection({
          id: 'test-thunder',
          name: '迅雷云盘',
          baseUrl: thunderBase,
          accessToken: input.apiKey?.trim() || input.password,
        });
        return {
          serverName: res.serverName,
          detectedKind: 'thunder',
        };
      }
      const normalized = normalizeMediaServerBaseUrl(input.baseUrl);
      if (!normalized) {
        throw new Error('请输入有效的 http:// 或 https:// 服务器地址。');
      }
      if (input.kind === 'openlist') {
        const res = await openListClient.testConnection({
          id: 'test-openlist',
          baseUrl: normalized,
          username: input.authMode === 'token' ? undefined : input.username?.trim(),
          accessToken: input.authMode === 'token' ? input.apiKey?.trim() : input.password,
          authMode: input.authMode === 'token' ? 'token' : 'password',
          rootPath: normalizeMediaServerRootPath(input.rootPath),
        });
        return {
          serverName: res.serverName,
          version: res.version,
          detectedKind: 'openlist',
          offlineTools: res.offlineTools,
        };
      }
      if (input.kind === 'webdav') {
        const res = await webdavClient.testConnection({
          baseUrl: normalized,
          username: input.username?.trim(),
          accessToken: input.password,
          rootPath: normalizeMediaServerRootPath(input.rootPath),
        });
        return {
          serverName: res.serverName,
          version: res.version,
          detectedKind: 'webdav',
        };
      }
      return client.getPublicInfo(normalized);
    },
    [client, openListClient, thunderClient, webdavClient],
  );

  const addOrUpdateServer = useCallback(
    async (input: SaveMediaServerInput): Promise<MediaServerConfig> => {
      const existing = input.id ? servers.find(s => s.id === input.id) : undefined;
      const rootPath = normalizeMediaServerRootPath(input.rootPath) ?? existing?.rootPath;

      if (input.kind === 'thunder') {
        const thunderBase = normalizeMediaServerBaseUrl(input.baseUrl) ?? THUNDER_API_BASE;
        const secret =
          input.apiKey?.trim() || input.password?.trim() || existing?.accessToken;
        if (!secret) {
          throw new Error('请先完成迅雷账号登录授权。');
        }
        await thunderClient.testConnection({
          id: existing?.id ?? 'test-thunder',
          name: input.name.trim() || '迅雷云盘',
          baseUrl: thunderBase,
          accessToken: secret,
        });
        const creds = parseThunderCredentials(secret);
        const nextServer: MediaServerConfig = {
          id: existing?.id ?? makeServerId('thunder'),
          kind: 'thunder',
          name: (input.name.trim() || '迅雷云盘').slice(0, 64),
          baseUrl: thunderBase,
          ...(creds?.userId ?? existing?.userId
            ? {userId: creds?.userId ?? existing?.userId}
            : {}),
          accessToken: secret,
          enabled: existing?.enabled ?? true,
          rootPath: rootPath ?? '/',
        };
        const nextList = existing
          ? servers.map(s => (s.id === existing.id ? nextServer : s))
          : [...servers, nextServer];
        await saveMediaServers(nextList);
        if (mountedRef.current) {
          setServers(nextList);
          syncServers(nextList).catch(() => undefined);
        }
        return nextServer;
      }

      const baseUrl = normalizeMediaServerBaseUrl(input.baseUrl);
      if (!baseUrl) {
        throw new Error('请输入有效的 http:// 或 https:// 服务器地址。');
      }

      if (input.kind === 'openlist') {
        const useToken = input.authMode === 'token' || input.authMode === 'apiKey';
        const username = useToken ? undefined : (input.username?.trim() || existing?.username);
        const secret = (useToken ? input.apiKey?.trim() : input.password) || existing?.accessToken;
        const testRes = await openListClient.testConnection({
          id: existing?.id ?? 'test-openlist',
          baseUrl,
          username,
          accessToken: secret,
          authMode: useToken ? 'token' : 'password',
          rootPath,
        });
        const nextServer: MediaServerConfig = {
          id: existing?.id ?? makeServerId('openlist'),
          kind: 'openlist',
          name: (input.name.trim() || 'OpenList 网盘').slice(0, 64),
          baseUrl,
          ...(username ? {username} : {}),
          ...(secret ? {accessToken: secret} : {}),
          enabled: existing?.enabled ?? true,
          serverVersion: testRes.version,
          rootPath: rootPath ?? '/',
          transportMode: input.transportMode ?? existing?.transportMode ?? 'proxy',
          offlineTool:
            input.offlineTool?.trim() ||
            existing?.offlineTool ||
            testRes.offlineTools[0] ||
            undefined,
          authMode: useToken ? 'token' : 'password',
        };
        const nextList = existing
          ? servers.map(s => (s.id === existing.id ? nextServer : s))
          : [...servers, nextServer];
        await saveMediaServers(nextList);
        if (mountedRef.current) {
          setServers(nextList);
          syncServers(nextList).catch(() => undefined);
        }
        return nextServer;
      }

      if (input.kind === 'webdav') {
        const username = input.username?.trim() || existing?.username;
        const secret = input.password || existing?.accessToken;
        const testRes = await webdavClient.testConnection({
          baseUrl,
          username,
          accessToken: secret,
          rootPath,
        });
        const nextServer: MediaServerConfig = {
          id: existing?.id ?? makeServerId('webdav'),
          kind: 'webdav',
          name: (input.name.trim() || 'WebDAV').slice(0, 64),
          baseUrl,
          ...(username ? {username} : {}),
          ...(secret ? {accessToken: secret} : {}),
          enabled: existing?.enabled ?? true,
          serverVersion: testRes.version,
          rootPath: rootPath ?? '/',
        };
        const nextList = existing
          ? servers.map(s => (s.id === existing.id ? nextServer : s))
          : [...servers, nextServer];
        await saveMediaServers(nextList);
        if (mountedRef.current) {
          setServers(nextList);
          syncServers(nextList).catch(() => undefined);
        }
        return nextServer;
      }

      const publicInfo = await client.getPublicInfo(baseUrl).catch(() => null);
      let accessToken = existing?.accessToken;
      let userId = existing?.userId;
      let username = existing?.username;

      if (input.authMode === 'apiKey') {
        const key = input.apiKey?.trim() || accessToken;
        if (!key) throw new Error('请输入有效的 API Key。');
        const verified = await client.verifyApiKey(baseUrl, key, input.userId?.trim() || userId);
        accessToken = verified.accessToken;
        userId = verified.userId;
        username = verified.username ?? username;
      } else {
        const cleanUser = input.username?.trim() ?? '';
        if (cleanUser && (input.password !== undefined || !accessToken)) {
          const auth = await client.authenticateByName(baseUrl, cleanUser, input.password ?? '');
          accessToken = auth.accessToken;
          userId = auth.userId;
          username = auth.username;
        } else if (!accessToken || !userId) {
          throw new Error('请输入用户名和密码以登录服务器。');
        }
      }

      const nextServer: MediaServerConfig = {
        id: existing?.id ?? makeServerId(input.kind),
        kind: input.kind,
        name: (input.name.trim() || publicInfo?.serverName || '媒体服务器').slice(0, 64),
        baseUrl,
        userId,
        username,
        enabled: existing?.enabled ?? true,
        serverVersion: publicInfo?.version ?? existing?.serverVersion,
        accessToken,
      };

      const nextList = existing
        ? servers.map(s => (s.id === existing.id ? nextServer : s))
        : [...servers, nextServer];

      await saveMediaServers(nextList);
      if (mountedRef.current) {
        setServers(nextList);
        syncServers(nextList).catch(() => undefined);
      }
      return nextServer;
    },
    [client, openListClient, servers, syncServers, thunderClient, webdavClient],
  );

  const reauthorizeThunderServer = useCallback(
    async (serverId: string): Promise<void> => {
      const target = serversRef.current.find(s => s.id === serverId && s.kind === 'thunder');
      if (!target) {
        throw new Error('未找到对应的迅雷云盘配置。');
      }
      const session = await authorizeThunder({requireFreshCapture: true});
      const serialized = serializeThunderCredentials(session);
      const nextList = serversRef.current.map(server =>
        server.id === serverId
          ? {
              ...server,
              accessToken: serialized,
              ...(session.userId ? {userId: session.userId} : {}),
            }
          : server,
      );
      await saveMediaServers(nextList);
      thunderClient.clearCache(serverId);
      if (mountedRef.current) {
        setServers(nextList);
        syncServers(nextList).catch(() => undefined);
      }
    },
    [syncServers, thunderClient],
  );

  const toggleServerEnabled = useCallback(
    async (serverId: string) => {
      const nextList = servers.map(server =>
        server.id === serverId ? {...server, enabled: !server.enabled} : server,
      );
      await saveMediaServers(nextList);
      if (mountedRef.current) {
        setServers(nextList);
        syncServers(nextList).catch(() => undefined);
      }
    },
    [servers, syncServers],
  );

  const removeServer = useCallback(
    async (serverId: string) => {
      const nextList = servers.filter(server => server.id !== serverId);
      await saveMediaServers(nextList);
      await removeRemotePlaybackHistoryForServer(serverId).catch(() => undefined);
      if (mountedRef.current) {
        setServers(nextList);
        syncServers(nextList).catch(() => undefined);
      }
    },
    [servers, syncServers],
  );

  const refreshAll = useCallback(async () => {
    await syncServers(servers);
  }, [servers, syncServers]);

  const listExploreOpenListBackends = useCallback(async (): Promise<RemoteBackendConfig[]> => {
    const backends = await loadRemoteBackends();
    return backends.filter(b => b.kind === 'openlist');
  }, []);

  const resolveTreeResumeMedia = useCallback(
    async (item: RemoteMediaItem): Promise<ImportedMedia | null> => {
      const server = serversRef.current.find(s => s.id === item.serverId);
      if (!server || !isTreeMediaServerKind(server.kind)) return null;
      if (server.kind === 'openlist') {
        const resolved = await openListClient.resolvePlayback(server, item.itemId);
        return remoteTreeEntryToImportedMedia(
          server,
          {name: item.name, path: item.itemId},
          resolved.streamUrl,
          resolved.subtitles,
        );
      }
      if (server.kind === 'thunder') {
        const resolved = await thunderClient.resolvePlayback(server, item.itemId);
        return remoteTreeEntryToImportedMedia(
          server,
          {name: item.name, path: item.itemId},
          resolved.streamUrl,
          resolved.subtitles,
          {userAgent: resolved.userAgent},
        );
      }
      const parentDir = parentRemoteTreePath(item.itemId);
      const siblingEntries = await webdavClient.listDirectory(server, parentDir).catch(() => []);
      const matchedEntry = siblingEntries.find(e => e.path === item.itemId);
      const subtitles = (matchedEntry?.subtitleEntries ?? [])
        .filter(sub => Boolean(sub.url))
        .map((sub, idx) => ({url: sub.url!, title: sub.name, isDefault: idx === 0}));
      const streamUrl = webdavClient.buildWebdavFileUrl(server, item.itemId);
      return remoteTreeEntryToImportedMedia(
        server,
        {name: item.name, path: item.itemId, modifiedMs: matchedEntry?.modifiedMs},
        streamUrl,
        subtitles,
      );
    },
    [openListClient, thunderClient, webdavClient],
  );

  syncServersRef.current = syncServers;
  const playbackSync = useMemo(
    () =>
      new RemotePlaybackSyncController(client, {
        onSessionSettled: () => {
          syncServersRef.current(serversRef.current).catch(() => undefined);
        },
      }),
    [client],
  );

  const beginPlaybackSession = useCallback(
    (sessionId: string, media: ImportedMedia, initialPositionMs = 0) => {
      if (media.sourceKind !== 'remote' || !media.remoteServerId) return;
      const server = serversRef.current.find(s => s.id === media.remoteServerId);
      if (server) playbackSync.beginSession(sessionId, media, server, initialPositionMs);
    },
    [playbackSync],
  );

  const syncPlaybackEvent = useCallback(
    (event: PlaybackEvent) => {
      playbackSync.handlePlaybackEvent(event);
    },
    [playbackSync],
  );

  const endPlaybackSession = useCallback(
    (sessionId: string | null, finalPositionMs?: number) => {
      if (sessionId) playbackSync.endSession(sessionId, finalPositionMs);
    },
    [playbackSync],
  );

  return {
    client,
    openListClient,
    webdavClient,
    thunderClient,
    ready,
    servers,
    storageWarning,
    runtimeById,
    viewsByServerId,
    resumeItems,
    testConnection,
    addOrUpdateServer,
    reauthorizeThunderServer,
    toggleServerEnabled,
    removeServer,
    refreshAll,
    listExploreOpenListBackends,
    resolveTreeResumeMedia,
    beginPlaybackSession,
    syncPlaybackEvent,
    endPlaybackSession,
  };
}

export type MediaServersController = ReturnType<typeof useMediaServers>;
