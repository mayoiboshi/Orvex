import {useCallback, useEffect, useMemo, useRef, useState} from 'react';

import type {ImportedMedia} from '../media/libraryState';
import type {PlaybackEvent} from '../native/OrvexVLCPlayer';
import {EmbyJellyfinClient, MediaServerApiError} from './embyJellyfinClient';
import {
  loadMediaServersWithStatus,
  normalizeMediaServerBaseUrl,
  saveMediaServers,
} from './mediaServerStore';
import type {
  MediaServerConfig,
  MediaServerKind,
  MediaServerRuntimeState,
  MediaServerStorageWarning,
  RemoteLibraryView,
  RemoteMediaItem,
} from './mediaServerTypes';
import {RemotePlaybackSyncController} from './remotePlaybackSync';

export type SaveMediaServerInput = {
  id?: string;
  kind: MediaServerKind;
  name: string;
  baseUrl: string;
  authMode: 'password' | 'apiKey';
  username?: string;
  password?: string;
  apiKey?: string;
  userId?: string;
};

export type TestMediaServerResult = {
  serverName: string;
  version?: string;
  detectedKind?: MediaServerKind;
};

function makeServerId(kind: MediaServerKind): string {
  return `${kind}-${Date.now().toString(36)}-${Math.random().toString(36).slice(2, 7)}`;
}

export function useMediaServers(clientArg?: EmbyJellyfinClient) {
  const client = useMemo(() => clientArg ?? new EmbyJellyfinClient(), [clientArg]);
  const [ready, setReady] = useState(false);
  const [servers, setServers] = useState<MediaServerConfig[]>([]);
  const [storageWarning, setStorageWarning] = useState<MediaServerStorageWarning>(null);
  const [runtimeById, setRuntimeById] = useState<Record<string, MediaServerRuntimeState>>({});
  const [viewsByServerId, setViewsByServerId] = useState<Record<string, RemoteLibraryView[]>>({});
  const [resumeItems, setResumeItems] = useState<RemoteMediaItem[]>([]);
  const mountedRef = useRef(true);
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

      await Promise.all(
        enabledServers.map(async server => {
          try {
            const [views, resume] = await Promise.all([
              client.getViews(server, controller.signal),
              client.getResumeItems(server, 16, controller.signal),
            ]);
            if (controller.signal.aborted || !mountedRef.current) return;
            nextViews[server.id] = views;
            allResume.push(...resume);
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
      );

      if (controller.signal.aborted || !mountedRef.current) return;
      allResume.sort((a, b) => (b.lastPlayedAtMs ?? 0) - (a.lastPlayedAtMs ?? 0));
      setViewsByServerId(nextViews);
      setResumeItems(allResume);
    },
    [client],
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
    async (baseUrl: string): Promise<TestMediaServerResult> => {
      const normalized = normalizeMediaServerBaseUrl(baseUrl);
      if (!normalized) {
        throw new Error('请输入有效的 http:// 或 https:// 服务器地址。');
      }
      return client.getPublicInfo(normalized);
    },
    [client],
  );

  const addOrUpdateServer = useCallback(
    async (input: SaveMediaServerInput): Promise<MediaServerConfig> => {
      const baseUrl = normalizeMediaServerBaseUrl(input.baseUrl);
      if (!baseUrl) {
        throw new Error('请输入有效的 http:// 或 https:// 服务器地址。');
      }
      const existing = input.id ? servers.find(s => s.id === input.id) : undefined;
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
    [client, servers, syncServers],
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
    ready,
    servers,
    storageWarning,
    runtimeById,
    viewsByServerId,
    resumeItems,
    testConnection,
    addOrUpdateServer,
    toggleServerEnabled,
    removeServer,
    refreshAll,
    beginPlaybackSession,
    syncPlaybackEvent,
    endPlaybackSession,
  };
}

export type MediaServersController = ReturnType<typeof useMediaServers>;
