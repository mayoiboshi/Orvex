import {useCallback, useEffect, useMemo, useRef, useState} from 'react';
import {Alert} from 'react-native';

import {loadMediaServers} from '../mediaServer/mediaServerStore';
import {downloadBridge} from './downloadBridge';
import type {
  DownloadEngineConfig,
  DownloadStateSnapshot,
  DownloadTaskSnapshot,
  OpenListEntry,
  RemoteBackendConfig,
  SearchResultItem,
  SearchSortMode,
  SearchSourceConfig,
  SearchSourceStatus,
  TorrentParseResult,
} from './downloadTypes';
import {
  extractFromHtmlMediaPage,
  extractFromOpenListFile,
  runIdempotentExtract,
} from './extractors';
import {parseManualDownloadInput} from './manualLinkParser';
import {
  loadRemoteBackends,
  loadSelectedDispatchTarget,
  saveRemoteBackends,
  saveSelectedDispatchTarget,
} from './remoteBackendStore';
import {
  addRemoteBackendTask,
  controlRemoteBackendTask,
  listRemoteBackendTasks,
} from './remoteRpcClient';
import {searchAcrossSources} from './searchProviders';
import {
  DEFAULT_PRESET_SOURCES,
  loadSearchSources,
  resetDefaultSearchSources,
  saveSearchSources,
} from './searchSourceStore';

export type ExploreSegment = 'search' | 'queue';

type CachedExploreUiState = {
  segment: ExploreSegment;
  searchQuery: string;
  sortMode: SearchSortMode;
  searchResults: SearchResultItem[];
  searchStatuses: SearchSourceStatus[];
  dispatchTarget: string;
};

const cachedExploreUiState: CachedExploreUiState = {
  segment: 'search',
  searchQuery: '',
  sortMode: 'seeders',
  searchResults: [],
  searchStatuses: [],
  dispatchTarget: 'local',
};

function parseRemoteTaskId(taskId: string): {backendId: string; rawId: string} | null {
  if (!taskId.startsWith('remote:')) return null;
  const parts = taskId.split(':');
  if (parts.length < 4) return null;
  return {backendId: parts[1], rawId: parts.slice(3).join(':')};
}

function mapThunderServersToBackends(
  servers: Awaited<ReturnType<typeof loadMediaServers>>,
): RemoteBackendConfig[] {
  return servers
    .filter(s => s.kind === 'thunder' && s.enabled)
    .map(s => ({
      id: s.id,
      name: s.name,
      kind: 'thunder',
      baseUrl: s.baseUrl,
      ...(s.accessToken ? {secret: s.accessToken} : {}),
      downloadDir: '/',
      enabled: true,
    }));
}

export function useDownloadController({
  onDownloadCompleted,
}: {
  onDownloadCompleted: (task: DownloadTaskSnapshot) => Promise<void> | void;
}) {
  const [segment, setSegment] = useState<ExploreSegment>(cachedExploreUiState.segment);
  const [searchQuery, setSearchQuery] = useState(cachedExploreUiState.searchQuery);
  const [sortMode, setSortMode] = useState<SearchSortMode>(cachedExploreUiState.sortMode);
  const [sources, setSources] = useState<SearchSourceConfig[]>(DEFAULT_PRESET_SOURCES);
  const [sourcesReady, setSourcesReady] = useState(false);
  const sourcesReadyRef = useRef(false);
  const sourcesRef = useRef<SearchSourceConfig[]>(DEFAULT_PRESET_SOURCES);
  sourcesRef.current = sources;
  const pendingTitleSearchRef = useRef<string | null>(null);
  const [searching, setSearching] = useState(false);
  const [startingResultId, setStartingResultId] = useState<string | null>(null);
  const [searchResults, setSearchResults] = useState<SearchResultItem[]>(cachedExploreUiState.searchResults);
  const [searchStatuses, setSearchStatuses] = useState<SearchSourceStatus[]>(cachedExploreUiState.searchStatuses);

  const [remoteBackends, setRemoteBackends] = useState<RemoteBackendConfig[]>([]);
  const [syncedThunderBackends, setSyncedThunderBackends] = useState<RemoteBackendConfig[]>([]);
  const [backendsReady, setBackendsReady] = useState(false);
  const [dispatchTarget, setDispatchTargetState] = useState<string>(cachedExploreUiState.dispatchTarget);
  const [remoteTasks, setRemoteTasks] = useState<DownloadTaskSnapshot[]>([]);
  const trackedOpenListTasksRef = useRef<Record<string, DownloadTaskSnapshot>>({});

  const allRemoteBackends = useMemo(
    () => [...remoteBackends, ...syncedThunderBackends],
    [remoteBackends, syncedThunderBackends],
  );

  const [snapshot, setSnapshot] = useState<DownloadStateSnapshot>({
    supported: downloadBridge.isSupported(),
    tasks: [],
    config: {downloadLimitKbps: 0, uploadLimitKbps: 0, keepAwake: false, httpMaxSegments: 8},
  });
  const [filePickerTaskId, setFilePickerTaskId] = useState<string | null>(null);
  const [pendingTorrentDraft, setPendingTorrentDraft] = useState<{path: string; parsed: TorrentParseResult} | null>(null);
  const [manualImportVisible, setManualImportVisible] = useState(false);
  const [sourcesModalVisible, setSourcesModalVisible] = useState(false);
  const [backendsModalVisible, setBackendsModalVisible] = useState(false);

  const completedCallbackRef = useRef(onDownloadCompleted);
  completedCallbackRef.current = onDownloadCompleted;
  const searchSeqRef = useRef(0);
  const autoRelinkAttemptedRef = useRef<Set<string>>(new Set());

  useEffect(() => {
    cachedExploreUiState.segment = segment;
    cachedExploreUiState.searchQuery = searchQuery;
    cachedExploreUiState.sortMode = sortMode;
    cachedExploreUiState.searchResults = searchResults;
    cachedExploreUiState.searchStatuses = searchStatuses;
    cachedExploreUiState.dispatchTarget = dispatchTarget;
  }, [segment, searchQuery, sortMode, searchResults, searchStatuses, dispatchTarget]);

  const activeRemoteBackend = useMemo(
    () => (dispatchTarget === 'local' ? null : allRemoteBackends.find(b => b.id === dispatchTarget && b.enabled) ?? null),
    [dispatchTarget, allRemoteBackends],
  );

  const setDispatchTarget = useCallback((nextTarget: string) => {
    const normalized = nextTarget.trim() || 'local';
    setDispatchTargetState(normalized);
    cachedExploreUiState.dispatchTarget = normalized;
    saveSelectedDispatchTarget(normalized).catch(() => undefined);
  }, []);

  const refreshRemoteTasks = useCallback(async (backendsList: RemoteBackendConfig[] = allRemoteBackends) => {
    const queryable = backendsList.filter(b => b.enabled);
    if (queryable.length === 0) {
      setRemoteTasks([]);
      return;
    }
    const settled = await Promise.allSettled(queryable.map(b => listRemoteBackendTasks(b)));
    const combined: DownloadTaskSnapshot[] = [];
    const seen = new Set<string>();
    for (const r of settled) {
      if (r.status === 'fulfilled') {
        for (const t of r.value) {
          seen.add(t.taskId);
          combined.push(t);
        }
      }
    }
    for (const [taskId, tracked] of Object.entries(trackedOpenListTasksRef.current)) {
      if (!seen.has(taskId) && backendsList.some(b => b.id === tracked.remoteBackendId && b.enabled)) {
        combined.push(tracked);
      } else if (seen.has(taskId)) {
        delete trackedOpenListTasksRef.current[taskId];
      }
    }
    setRemoteTasks(combined);
  }, [allRemoteBackends]);

  const runSearch = useCallback(async (overrideQuery?: string, overrideSort?: SearchSortMode, overrideSources?: SearchSourceConfig[]) => {
    const q = (overrideQuery ?? searchQuery).trim();
    if (!q) {
      setSearchResults([]);
      setSearchStatuses([]);
      return;
    }
    const seq = ++searchSeqRef.current;
    setSearching(true);
    try {
      const result = await searchAcrossSources(q, overrideSources ?? sourcesRef.current, {
        sortMode: overrideSort ?? sortMode,
      });
      if (seq !== searchSeqRef.current) return;
      setSearchResults(result.items);
      setSearchStatuses(result.statuses);
    } finally {
      if (seq === searchSeqRef.current) setSearching(false);
    }
  }, [searchQuery, sortMode]);

  useEffect(() => {
    let active = true;
    loadSearchSources()
      .then(loaded => {
        if (!active) return;
        sourcesRef.current = loaded;
        setSources(loaded);
        sourcesReadyRef.current = true;
        setSourcesReady(true);
        const queued = pendingTitleSearchRef.current;
        if (queued) {
          pendingTitleSearchRef.current = null;
          runSearch(queued, undefined, loaded).catch(() => undefined);
        }
      })
      .catch(() => {
        if (!active) return;
        sourcesReadyRef.current = true;
        setSourcesReady(true);
      });
    Promise.all([loadRemoteBackends(), loadSelectedDispatchTarget(), loadMediaServers().catch(() => [])])
      .then(([loadedBackends, savedTarget, mediaServers]) => {
        if (!active) return;
        const thunderBackends = mapThunderServersToBackends(mediaServers);
        const combined = [...loadedBackends, ...thunderBackends];
        setRemoteBackends(loadedBackends);
        setSyncedThunderBackends(thunderBackends);
        const validTarget =
          savedTarget !== 'local' && combined.some(b => b.id === savedTarget && b.enabled)
            ? savedTarget
            : 'local';
        setDispatchTargetState(validTarget);
        cachedExploreUiState.dispatchTarget = validTarget;
        setBackendsReady(true);
      })
      .catch(() => {
        if (active) setBackendsReady(true);
      });

    if (downloadBridge.isSupported()) {
      downloadBridge.getStateSnapshot().then(snap => {
        if (active) setSnapshot(snap);
      }).catch(() => undefined);
    }

    const unsubState = downloadBridge.subscribeStateChange(nextSnap => {
      if (active) setSnapshot(nextSnap);
    });
    const unsubDone = downloadBridge.subscribeCompleted(task => {
      if (active) completedCallbackRef.current(task);
    });
    return () => {
      active = false;
      unsubState();
      unsubDone();
    };
  }, [runSearch]);

  useEffect(() => {
    if (!backendsModalVisible) return undefined;
    let active = true;
    loadMediaServers()
      .then(servers => {
        if (active) setSyncedThunderBackends(mapThunderServersToBackends(servers));
      })
      .catch(() => undefined);
    return () => {
      active = false;
    };
  }, [backendsModalVisible]);

  useEffect(() => {
    if (segment !== 'queue') return undefined;
    const hasPollable = allRemoteBackends.some(b => b.enabled);
    if (!hasPollable) {
      setRemoteTasks([]);
      return undefined;
    }
    refreshRemoteTasks(allRemoteBackends).catch(() => undefined);
    const id = setInterval(() => {
      refreshRemoteTasks(allRemoteBackends).catch(() => undefined);
    }, 3000);
    return () => clearInterval(id);
  }, [segment, allRemoteBackends, refreshRemoteTasks]);

  const autoRelinkTask = useCallback(async (taskId: string) => {
    const task = snapshot.tasks.find(t => t.taskId === taskId);
    if (!task?.extractorHint) {
      Alert.alert('无法自动刷新', '该任务未记录可重跑的直链提取器上下文');
      return false;
    }
    try {
      const extracted = await runIdempotentExtract(task.extractorHint, remoteBackends);
      await downloadBridge.relinkHttpDownload(task.taskId, extracted.uri, {headers: extracted.headers});
      return true;
    } catch (err) {
      Alert.alert('自动 Relink 失败', err instanceof Error ? err.message : '无法刷新过期直链');
      return false;
    }
  }, [snapshot.tasks, remoteBackends]);

  useEffect(() => {
    for (const task of snapshot.tasks) {
      if (task.state !== 'expired') {
        autoRelinkAttemptedRef.current.delete(task.taskId);
        continue;
      }
      if (!task.extractorHint || autoRelinkAttemptedRef.current.has(task.taskId)) continue;
      if (task.extractorHint.extractorId === 'openlist' && !backendsReady) continue;
      autoRelinkAttemptedRef.current.add(task.taskId);
      runIdempotentExtract(task.extractorHint, remoteBackends)
        .then(extracted => downloadBridge.relinkHttpDownload(task.taskId, extracted.uri, {headers: extracted.headers}))
        .catch(() => undefined);
    }
  }, [snapshot.tasks, remoteBackends, backendsReady]);

  const changeSortMode = useCallback((nextSort: SearchSortMode) => {
    setSortMode(nextSort);
    if (searchQuery.trim()) {
      runSearch(searchQuery, nextSort).catch(() => undefined);
    }
  }, [runSearch, searchQuery]);

  const updateSources = useCallback(async (next: SearchSourceConfig[]) => {
    const saved = await saveSearchSources(next);
    setSources(saved);
    return saved;
  }, []);

  const restoreDefaultSources = useCallback(async () => {
    const defaults = await resetDefaultSearchSources();
    setSources(defaults);
    return defaults;
  }, []);

  const updateRemoteBackends = useCallback(async (next: RemoteBackendConfig[]) => {
    const saved = await saveRemoteBackends(next.filter(b => b.kind !== 'thunder'));
    setRemoteBackends(saved);
    const combined = [...saved, ...syncedThunderBackends];
    if (dispatchTarget !== 'local' && !combined.some(b => b.id === dispatchTarget && b.enabled)) {
      setDispatchTarget('local');
    }
    return combined;
  }, [dispatchTarget, setDispatchTarget, syncedThunderBackends]);

  const startSearchResultDownload = useCallback(async (item: SearchResultItem) => {
    if (startingResultId === item.id) return;
    setStartingResultId(item.id);
    try {
      if (activeRemoteBackend) {
        const uri = item.downloadKind === 'magnet' || !item.infoHash
          ? item.downloadUrl
          : item.downloadUrl;
        const submittedId = await addRemoteBackendTask(activeRemoteBackend, uri);
        if ((activeRemoteBackend.kind === 'openlist' || activeRemoteBackend.kind === 'thunder') && submittedId) {
          const now = Date.now();
          const taskId = `remote:${activeRemoteBackend.id}:${activeRemoteBackend.kind}:${submittedId}`;
          trackedOpenListTasksRef.current[taskId] = {
            taskId,
            engineKind: 'remote-rpc',
            kind: 'http',
            title: item.title || `${activeRemoteBackend.kind === 'thunder' ? '迅雷离线' : 'OpenList'} #${submittedId}`,
            sourceURI: submittedId,
            savePath: activeRemoteBackend.downloadDir || '/',
            state: 'queued',
            progress: 0,
            totalBytes: item.sizeBytes ?? 0,
            downloadedBytes: 0,
            downloadRateBps: 0,
            uploadRateBps: 0,
            numPeers: 0,
            numSeeds: 0,
            hasMetadata: true,
            sequential: false,
            keepAwake: false,
            remoteBackendId: activeRemoteBackend.id,
            remoteBackendName: activeRemoteBackend.name,
            files: [],
            createdAtMs: now,
            updatedAtMs: now,
          };
        }
        setSegment('queue');
        refreshRemoteTasks().catch(() => undefined);
        return;
      }

      if (item.downloadKind === 'magnet') {
        const created = await downloadBridge.addMagnet(item.downloadUrl, {
          title: item.title,
          sequential: false,
          metadataOnly: true,
        });
        setSegment('queue');
        setFilePickerTaskId(created.taskId);
        return;
      }
      if (item.downloadKind === 'torrent') {
        try {
          const localPath = await downloadBridge.downloadRemoteTorrentFile(item.downloadUrl);
          const parsed = await downloadBridge.parseTorrentFile(localPath);
          setPendingTorrentDraft({path: localPath, parsed});
          return;
        } catch (torrentErr) {
          if (item.infoHash) {
            const magnet = `magnet:?xt=urn:btih:${item.infoHash}&dn=${encodeURIComponent(item.title)}`;
            const created = await downloadBridge.addMagnet(magnet, {
              title: item.title,
              sequential: false,
              metadataOnly: true,
            });
            setSegment('queue');
            setFilePickerTaskId(created.taskId);
            return;
          }
          throw torrentErr;
        }
      }
      await downloadBridge.addHttpDownload(item.downloadUrl, {title: item.title});
      setSegment('queue');
    } catch (err) {
      Alert.alert('无法启动下载', err instanceof Error ? err.message : '请检查链接或下载后端状态');
    } finally {
      setStartingResultId(prev => (prev === item.id ? null : prev));
    }
  }, [startingResultId, activeRemoteBackend, refreshRemoteTasks]);

  const submitManualLink = useCallback(async (
    rawUrl: string,
    customTitle?: string,
    options: {referer?: string; extractPage?: boolean} = {},
  ) => {
    const parsed = parseManualDownloadInput(rawUrl);
    if (!parsed.ok) {
      Alert.alert('链接无效', parsed.error);
      return false;
    }
    try {
      const title = customTitle?.trim() || parsed.titleHint || null;
      const customHeaders: Record<string, string> | undefined = options.referer?.trim()
        ? {Referer: options.referer.trim()}
        : undefined;

      let resolvedKind = parsed.kind;
      let resolvedUri = parsed.uri;
      let resolvedTitle = title;
      let resolvedHeaders: Record<string, string> | undefined = customHeaders;
      let resolvedHint: DownloadTaskSnapshot['extractorHint'];

      if (parsed.kind === 'http' && (options.extractPage || parsed.likelyWebPage)) {
        try {
          const extracted = await extractFromHtmlMediaPage(parsed.uri);
          resolvedKind = extracted.kind;
          resolvedUri = extracted.uri;
          resolvedTitle = customTitle?.trim() || extracted.titleHint || title;
          resolvedHeaders = {...extracted.headers, ...customHeaders};
          resolvedHint = extracted.extractorHint;
        } catch (extractErr) {
          if (options.extractPage) throw extractErr;
        }
      }

      if (activeRemoteBackend) {
        if (resolvedKind === 'hls' && activeRemoteBackend.kind === 'qbittorrent') {
          throw new Error('qBittorrent 不支持直接抓取 HLS m3u8，请切换本机或 aria2');
        }
        const submittedId = await addRemoteBackendTask(activeRemoteBackend, resolvedUri);
        if ((activeRemoteBackend.kind === 'openlist' || activeRemoteBackend.kind === 'thunder') && submittedId) {
          const now = Date.now();
          const taskId = `remote:${activeRemoteBackend.id}:${activeRemoteBackend.kind}:${submittedId}`;
          trackedOpenListTasksRef.current[taskId] = {
            taskId,
            engineKind: 'remote-rpc',
            kind: 'http',
            title: resolvedTitle || `${activeRemoteBackend.kind === 'thunder' ? '迅雷离线' : 'OpenList'} #${submittedId}`,
            sourceURI: submittedId,
            savePath: activeRemoteBackend.downloadDir || '/',
            state: 'queued',
            progress: 0,
            totalBytes: 0,
            downloadedBytes: 0,
            downloadRateBps: 0,
            uploadRateBps: 0,
            numPeers: 0,
            numSeeds: 0,
            hasMetadata: true,
            sequential: false,
            keepAwake: false,
            remoteBackendId: activeRemoteBackend.id,
            remoteBackendName: activeRemoteBackend.name,
            files: [],
            createdAtMs: now,
            updatedAtMs: now,
          };
        }
        setManualImportVisible(false);
        setSegment('queue');
        refreshRemoteTasks().catch(() => undefined);
        return true;
      }

      if (resolvedKind === 'magnet') {
        const task = await downloadBridge.addMagnet(resolvedUri, {
          title: resolvedTitle,
          sequential: false,
          metadataOnly: true,
        });
        setManualImportVisible(false);
        setSegment('queue');
        setFilePickerTaskId(task.taskId);
        return true;
      }
      if (resolvedKind === 'torrent') {
        const localPath = await downloadBridge.downloadRemoteTorrentFile(resolvedUri);
        const torrentMeta = await downloadBridge.parseTorrentFile(localPath);
        setManualImportVisible(false);
        setPendingTorrentDraft({path: localPath, parsed: torrentMeta});
        return true;
      }
      if (resolvedKind === 'hls') {
        await downloadBridge.addHlsDownload(resolvedUri, {
          title: resolvedTitle,
          headers: resolvedHeaders,
          ...(resolvedHint ? {extractorHint: resolvedHint} : {}),
        });
        setManualImportVisible(false);
        setSegment('queue');
        return true;
      }

      await downloadBridge.addHttpDownload(resolvedUri, {
        title: resolvedTitle,
        headers: resolvedHeaders,
        ...(resolvedHint ? {extractorHint: resolvedHint} : {}),
      });
      setManualImportVisible(false);
      setSegment('queue');
      return true;
    } catch (err) {
      Alert.alert('导入失败', err instanceof Error ? err.message : '无法添加下载任务');
      return false;
    }
  }, [activeRemoteBackend, refreshRemoteTasks]);

  const pullOpenListFileToLocal = useCallback(async (backend: RemoteBackendConfig, entry: OpenListEntry) => {
    try {
      const extracted = await extractFromOpenListFile(backend, entry.path);
      if (extracted.kind === 'hls') {
        await downloadBridge.addHlsDownload(extracted.uri, {
          title: extracted.titleHint ?? entry.name,
          headers: extracted.headers,
          extractorHint: extracted.extractorHint,
        });
      } else {
        await downloadBridge.addHttpDownload(extracted.uri, {
          title: extracted.titleHint ?? entry.name,
          headers: extracted.headers,
          extractorHint: extracted.extractorHint,
        });
      }
      setBackendsModalVisible(false);
      setSegment('queue');
    } catch (err) {
      Alert.alert('拉取直链失败', err instanceof Error ? err.message : '无法从 OpenList 获取下载地址');
    }
  }, []);

  const pickLocalTorrentFile = useCallback(async () => {
    try {
      const path = await downloadBridge.pickTorrentFile();
      if (!path) return;
      const parsed = await downloadBridge.parseTorrentFile(path);
      setManualImportVisible(false);
      setPendingTorrentDraft({path, parsed});
    } catch (err) {
      Alert.alert('解析种子失败', err instanceof Error ? err.message : '无法读取所选 .torrent 文件');
    }
  }, []);

  const confirmTorrentDraft = useCallback(async (priorities: number[], sequential: boolean) => {
    if (!pendingTorrentDraft) return;
    try {
      await downloadBridge.addTorrentFile(pendingTorrentDraft.path, {
        title: pendingTorrentDraft.parsed.name,
        sequential,
        priorities,
      });
      setPendingTorrentDraft(null);
      setSegment('queue');
    } catch (err) {
      Alert.alert('启动种子失败', err instanceof Error ? err.message : '无法加入下载队列');
    }
  }, [pendingTorrentDraft]);

  const applyTaskFilePriorities = useCallback(async (taskId: string, priorities: number[]) => {
    await downloadBridge.setFilePriorities(taskId, priorities);
    setFilePickerTaskId(null);
  }, []);

  const pauseTask = useCallback(async (taskId: string) => {
    const parsedRemote = parseRemoteTaskId(taskId);
    if (parsedRemote) {
      const backend = allRemoteBackends.find(b => b.id === parsedRemote.backendId);
      if (!backend) return false;
      await controlRemoteBackendTask(backend, parsedRemote.rawId, 'pause', false);
      await refreshRemoteTasks();
      return true;
    }
    return downloadBridge.pauseTask(taskId);
  }, [allRemoteBackends, refreshRemoteTasks]);

  const resumeTask = useCallback(async (taskId: string) => {
    const parsedRemote = parseRemoteTaskId(taskId);
    if (parsedRemote) {
      const backend = allRemoteBackends.find(b => b.id === parsedRemote.backendId);
      if (!backend) return false;
      await controlRemoteBackendTask(backend, parsedRemote.rawId, 'resume', false);
      await refreshRemoteTasks();
      return true;
    }
    return downloadBridge.resumeTask(taskId);
  }, [allRemoteBackends, refreshRemoteTasks]);

  const removeTask = useCallback(async (taskId: string, deleteFiles: boolean) => {
    const parsedRemote = parseRemoteTaskId(taskId);
    if (parsedRemote) {
      const backend = allRemoteBackends.find(b => b.id === parsedRemote.backendId);
      if (!backend) return false;
      await controlRemoteBackendTask(backend, parsedRemote.rawId, 'remove', deleteFiles);
      delete trackedOpenListTasksRef.current[taskId];
      await refreshRemoteTasks();
      return true;
    }
    return downloadBridge.removeTask(taskId, deleteFiles);
  }, [allRemoteBackends, refreshRemoteTasks]);

  const setSequential = useCallback((taskId: string, enabled: boolean) => {
    return downloadBridge.setSequential(taskId, enabled);
  }, []);

  const updateConfig = useCallback(async (next: DownloadEngineConfig) => {
    const snap = await downloadBridge.setConfig(next);
    setSnapshot(snap);
  }, []);

  const relinkTask = useCallback(async (taskId: string, newUrl: string) => {
    try {
      await downloadBridge.relinkHttpDownload(taskId, newUrl);
      return true;
    } catch (err) {
      Alert.alert('Relink 失败', err instanceof Error ? err.message : '无法校验或恢复新直链');
      return false;
    }
  }, []);

  const searchForTitle = useCallback((title: string) => {
    const trimmed = title.trim();
    setSegment('search');
    setSearchQuery(trimmed);
    if (!trimmed) return;
    if (!sourcesReadyRef.current) {
      pendingTitleSearchRef.current = trimmed;
      return;
    }
    runSearch(trimmed).catch(() => undefined);
  }, [runSearch]);

  const mergedSnapshot = useMemo<DownloadStateSnapshot>(() => ({
    ...snapshot,
    tasks: [...snapshot.tasks, ...remoteTasks],
  }), [snapshot, remoteTasks]);

  const filePickerTask = filePickerTaskId
    ? snapshot.tasks.find(t => t.taskId === filePickerTaskId) ?? null
    : null;

  return {
    segment,
    setSegment,
    searchQuery,
    setSearchQuery,
    sortMode,
    changeSortMode,
    sources,
    sourcesReady,
    updateSources,
    restoreDefaultSources,
    remoteBackends: allRemoteBackends,
    updateRemoteBackends,
    dispatchTarget,
    setDispatchTarget,
    activeRemoteBackend,
    searching,
    startingResultId,
    searchResults,
    searchStatuses,
    runSearch,
    searchForTitle,
    snapshot: mergedSnapshot,
    filePickerTask,
    setFilePickerTaskId,
    pendingTorrentDraft,
    setPendingTorrentDraft,
    manualImportVisible,
    setManualImportVisible,
    sourcesModalVisible,
    setSourcesModalVisible,
    backendsModalVisible,
    setBackendsModalVisible,
    startSearchResultDownload,
    submitManualLink,
    pullOpenListFileToLocal,
    pickLocalTorrentFile,
    confirmTorrentDraft,
    applyTaskFilePriorities,
    pauseTask,
    resumeTask,
    removeTask,
    setSequential,
    updateConfig,
    relinkTask,
    autoRelinkTask,
  };
}
