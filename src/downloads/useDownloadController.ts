import {useCallback, useEffect, useRef, useState} from 'react';
import {Alert} from 'react-native';

import {downloadBridge} from './downloadBridge';
import type {
  DownloadEngineConfig,
  DownloadStateSnapshot,
  DownloadTaskSnapshot,
  SearchResultItem,
  SearchSortMode,
  SearchSourceConfig,
  SearchSourceStatus,
  TorrentParseResult,
} from './downloadTypes';
import {parseManualDownloadInput} from './manualLinkParser';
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
};

const cachedExploreUiState: CachedExploreUiState = {
  segment: 'search',
  searchQuery: '',
  sortMode: 'seeders',
  searchResults: [],
  searchStatuses: [],
};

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
  const [snapshot, setSnapshot] = useState<DownloadStateSnapshot>({
    supported: downloadBridge.isSupported(),
    tasks: [],
    config: {downloadLimitKbps: 0, uploadLimitKbps: 0, keepAwake: false},
  });
  const [filePickerTaskId, setFilePickerTaskId] = useState<string | null>(null);
  const [pendingTorrentDraft, setPendingTorrentDraft] = useState<{path: string; parsed: TorrentParseResult} | null>(null);
  const [manualImportVisible, setManualImportVisible] = useState(false);
  const [sourcesModalVisible, setSourcesModalVisible] = useState(false);

  const completedCallbackRef = useRef(onDownloadCompleted);
  completedCallbackRef.current = onDownloadCompleted;
  const searchSeqRef = useRef(0);

  useEffect(() => {
    cachedExploreUiState.segment = segment;
    cachedExploreUiState.searchQuery = searchQuery;
    cachedExploreUiState.sortMode = sortMode;
    cachedExploreUiState.searchResults = searchResults;
    cachedExploreUiState.searchStatuses = searchStatuses;
  }, [segment, searchQuery, sortMode, searchResults, searchStatuses]);

  useEffect(() => {
    let active = true;
    loadSearchSources().then(loaded => {
      if (active) setSources(loaded);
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

  const startSearchResultDownload = useCallback(async (item: SearchResultItem) => {
    if (startingResultId === item.id) return;
    setStartingResultId(item.id);
    try {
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
      await downloadBridge.addHttpDownload(item.downloadUrl, item.title);
      setSegment('queue');
    } catch (err) {
      Alert.alert('无法启动下载', err instanceof Error ? err.message : '请检查链接或原生下载模块状态');
    } finally {
      setStartingResultId(prev => (prev === item.id ? null : prev));
    }
  }, [startingResultId]);

  const submitManualLink = useCallback(async (rawUrl: string, customTitle?: string) => {
    const parsed = parseManualDownloadInput(rawUrl);
    if (!parsed.ok) {
      Alert.alert('链接无效', parsed.error);
      return false;
    }
    try {
      const title = customTitle?.trim() || parsed.titleHint || null;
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
      await downloadBridge.addHttpDownload(parsed.uri, title);
      setManualImportVisible(false);
      setSegment('queue');
      return true;
    } catch (err) {
      Alert.alert('导入失败', err instanceof Error ? err.message : '无法添加下载任务');
      return false;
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

  const pauseTask = useCallback((taskId: string) => downloadBridge.pauseTask(taskId), []);
  const resumeTask = useCallback((taskId: string) => downloadBridge.resumeTask(taskId), []);
  const removeTask = useCallback((taskId: string, deleteFiles: boolean) => {
    return downloadBridge.removeTask(taskId, deleteFiles);
  }, []);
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
    searching,
    startingResultId,
    searchResults,
    searchStatuses,
    runSearch,
    searchForTitle,
    snapshot,
    filePickerTask,
    setFilePickerTaskId,
    pendingTorrentDraft,
    setPendingTorrentDraft,
    manualImportVisible,
    setManualImportVisible,
    sourcesModalVisible,
    setSourcesModalVisible,
    startSearchResultDownload,
    submitManualLink,
    pickLocalTorrentFile,
    confirmTorrentDraft,
    applyTaskFilePriorities,
    pauseTask,
    resumeTask,
    removeTask,
    setSequential,
    updateConfig,
    relinkTask,
  };
}
