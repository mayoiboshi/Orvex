import {useCallback, useEffect, useMemo, useRef, useState} from 'react';
import {Alert} from 'react-native';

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
import {loadRemoteBackends, saveRemoteBackends} from './remoteBackendStore';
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

export function useDownloadController({
  onDownloadCompleted,
}: {
  onDownloadCompleted: (task: DownloadTaskSnapshot) => Promise<void> | void;
}) {
  const [segment, setSegment] = useState<ExploreSegment>(cachedExploreUiState.segment);
  const [searchQuery, setSearchQuery] = useState(cachedExploreUiState.searchQuery);
  const [sortMode, setSortMode] = useState<SearchSortMode>(cachedExploreUiState.sortMode);
  const [sources, setSources] = useState<SearchSourceConfig[]>(DEFAULT_PRESET_SOURCES);
  const [searching, setSearching] = useState(false);
  const [startingResultId, setStartingResultId] = useState<string | null>(null);
  const [searchResults, setSearchResults] = useState<SearchResultItem[]>(cachedExploreUiState.searchResults);
  const [searchStatuses, setSearchStatuses] = useState<SearchSourceStatus[]>(cachedExploreUiState.searchStatuses);

  const [remoteBackends, setRemoteBackends] = useState<RemoteBackendConfig[]>([]);
  const [dispatchTarget, setDispatchTarget] = useState<string>(cachedExploreUiState.dispatchTarget);
  const [remoteTasks, setRemoteTasks] = useState<DownloadTaskSnapshot[]>([]);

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
    () => (dispatchTarget === 'local' ? null : remoteBackends.find(b => b.id === dispatchTarget && b.enabled) ?? null),
    [dispatchTarget, remoteBackends],
  );

  const refreshRemoteTasks = useCallback(async (backendsList: RemoteBackendConfig[] = remoteBackends) => {
    const queryable = backendsList.filter(b => b.enabled && (b.kind === 'aria2' || b.kind === 'qbittorrent'));
    if (queryable.length === 0) {
      setRemoteTasks([]);
      return;
    }
    const settled = await Promise.allSettled(queryable.map(b => listRemoteBackendTasks(b)));
    const combined: DownloadTaskSnapshot[] = [];
    for (const r of settled) {
      if (r.status === 'fulfilled') combined.push(...r.value);
    }
    setRemoteTasks(combined);
  }, [remoteBackends]);

  useEffect(() => {
    let active = true;
    loadSearchSources().then(loaded => {
      if (active) setSources(loaded);
    }).catch(() => undefined);
    loadRemoteBackends().then(loaded => {
      if (active) setRemoteBackends(loaded);
    }).catch(() => undefined);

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
  }, []);

  useEffect(() => {
    if (segment !== 'queue') return undefined;
    const hasPollable = remoteBackends.some(b => b.enabled && (b.kind === 'aria2' || b.kind === 'qbittorrent'));
    if (!hasPollable) {
      setRemoteTasks([]);
      return undefined;
    }
    refreshRemoteTasks(remoteBackends).catch(() => undefined);
    const id = setInterval(() => {
      refreshRemoteTasks(remoteBackends).catch(() => undefined);
    }, 3000);
    return () => clearInterval(id);
  }, [segment, remoteBackends, refreshRemoteTasks]);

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
      if (task.extractorHint && !autoRelinkAttemptedRef.current.has(task.taskId)) {
        autoRelinkAttemptedRef.current.add(task.taskId);
        runIdempotentExtract(task.extractorHint, remoteBackends)
          .then(extracted => downloadBridge.relinkHttpDownload(task.taskId, extracted.uri, {headers: extracted.headers}))
          .catch(() => undefined);
      }
    }
  }, [snapshot.tasks, remoteBackends]);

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
      const result = await searchAcrossSources(q, overrideSources ?? sources, {
        sortMode: overrideSort ?? sortMode,
      });
      if (seq !== searchSeqRef.current) return;
      setSearchResults(result.items);
      setSearchStatuses(result.statuses);
    } finally {
      if (seq === searchSeqRef.current) setSearching(false);
    }
  }, [searchQuery, sortMode, sources]);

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
    const saved = await saveRemoteBackends(next);
    setRemoteBackends(saved);
    if (dispatchTarget !== 'local' && !saved.some(b => b.id === dispatchTarget && b.enabled)) {
      setDispatchTarget('local');
    }
    return saved;
  }, [dispatchTarget]);

  const startSearchResultDownload = useCallback(async (item: SearchResultItem) => {
    if (startingResultId === item.id) return;
    setStartingResultId(item.id);
    try {
      if (activeRemoteBackend) {
        const uri = item.downloadKind === 'magnet' || !item.infoHash
          ? item.downloadUrl
          : item.downloadUrl;
        await addRemoteBackendTask(activeRemoteBackend, uri);
        if (activeRemoteBackend.kind === 'openlist') {
          Alert.alert('已提交云离线', `任务已发送至「${activeRemoteBackend.name}」离线队列`);
        } else {
          setSegment('queue');
          refreshRemoteTasks().catch(() => undefined);
        }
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
      if (activeRemoteBackend && (parsed.kind === 'magnet' || parsed.kind === 'torrent' || !options.extractPage)) {
        await addRemoteBackendTask(activeRemoteBackend, parsed.uri);
        setManualImportVisible(false);
        if (activeRemoteBackend.kind === 'openlist') {
          Alert.alert('已提交云离线', `已推送到「${activeRemoteBackend.name}」`);
        } else {
          setSegment('queue');
          refreshRemoteTasks().catch(() => undefined);
        }
        return true;
      }

      const title = customTitle?.trim() || parsed.titleHint || null;
      const customHeaders = options.referer?.trim() ? {Referer: options.referer.trim()} : undefined;

      if (parsed.kind === 'magnet') {
        const task = await downloadBridge.addMagnet(parsed.uri, {
          title,
          sequential: false,
          metadataOnly: true,
        });
        setManualImportVisible(false);
        setSegment('queue');
        setFilePickerTaskId(task.taskId);
        return true;
      }
      if (parsed.kind === 'torrent') {
        const localPath = await downloadBridge.downloadRemoteTorrentFile(parsed.uri);
        const torrentMeta = await downloadBridge.parseTorrentFile(localPath);
        setManualImportVisible(false);
        setPendingTorrentDraft({path: localPath, parsed: torrentMeta});
        return true;
      }
      if (parsed.kind === 'hls') {
        await downloadBridge.addHlsDownload(parsed.uri, {title, headers: customHeaders});
        setManualImportVisible(false);
        setSegment('queue');
        return true;
      }

      if (options.extractPage || parsed.likelyWebPage) {
        try {
          const extracted = await extractFromHtmlMediaPage(parsed.uri);
          const mergedHeaders = {...extracted.headers, ...customHeaders};
          const chosenTitle = customTitle?.trim() || extracted.titleHint || title;
          if (extracted.kind === 'hls') {
            await downloadBridge.addHlsDownload(extracted.uri, {
              title: chosenTitle,
              headers: mergedHeaders,
              extractorHint: extracted.extractorHint,
            });
          } else {
            await downloadBridge.addHttpDownload(extracted.uri, {
              title: chosenTitle,
              headers: mergedHeaders,
              extractorHint: extracted.extractorHint,
            });
          }
          setManualImportVisible(false);
          setSegment('queue');
          return true;
        } catch (extractErr) {
          if (options.extractPage) throw extractErr;
        }
      }

      await downloadBridge.addHttpDownload(parsed.uri, {title, headers: customHeaders});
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
      const backend = remoteBackends.find(b => b.id === parsedRemote.backendId);
      if (!backend) return false;
      await controlRemoteBackendTask(backend, parsedRemote.rawId, 'pause', false);
      await refreshRemoteTasks();
      return true;
    }
    return downloadBridge.pauseTask(taskId);
  }, [remoteBackends, refreshRemoteTasks]);

  const resumeTask = useCallback(async (taskId: string) => {
    const parsedRemote = parseRemoteTaskId(taskId);
    if (parsedRemote) {
      const backend = remoteBackends.find(b => b.id === parsedRemote.backendId);
      if (!backend) return false;
      await controlRemoteBackendTask(backend, parsedRemote.rawId, 'resume', false);
      await refreshRemoteTasks();
      return true;
    }
    return downloadBridge.resumeTask(taskId);
  }, [remoteBackends, refreshRemoteTasks]);

  const removeTask = useCallback(async (taskId: string, deleteFiles: boolean) => {
    const parsedRemote = parseRemoteTaskId(taskId);
    if (parsedRemote) {
      const backend = remoteBackends.find(b => b.id === parsedRemote.backendId);
      if (!backend) return false;
      await controlRemoteBackendTask(backend, parsedRemote.rawId, 'remove', deleteFiles);
      await refreshRemoteTasks();
      return true;
    }
    return downloadBridge.removeTask(taskId, deleteFiles);
  }, [remoteBackends, refreshRemoteTasks]);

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
    if (trimmed) {
      runSearch(trimmed).catch(() => undefined);
    }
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
    updateSources,
    restoreDefaultSources,
    remoteBackends,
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
