import React, {useEffect, useLayoutEffect, useMemo, useRef, useState} from 'react';
import {
  Alert,
  AppState,
  Platform,
  Pressable,
  StatusBar,
  StyleSheet,
  Text,
  useColorScheme,
  useWindowDimensions,
  View,
} from 'react-native';
import {SafeAreaProvider, useSafeAreaInsets} from 'react-native-safe-area-context';

import {
  APP_TABS,
  formatHomeDateSubtitle,
  HeaderAction,
  libraryPageInset,
  type Tab,
  TabButton,
} from './src/app/AppChrome';
import {useAppPreferences} from './src/app/useAppPreferences';
import {useMediaCatalog} from './src/app/useMediaCatalog';
import {useMetadataCatalog} from './src/app/useMetadataCatalog';
import {HomePage} from './src/home/HomePage';
import {buildHomeViewModel} from './src/home/homeViewModel';
import {useHomeModulePreferences} from './src/homepage/homeModulePreferences';
import {animeDisplayTitle} from './src/media/animeFilename';
import {formatTime} from './src/media/displayFormat';
import {saveFileReferenceGrant} from './src/media/fileReferenceStore';
import {folderAccess} from './src/media/folderAccess';
import {homeRecentGridLayout} from './src/media/homeRecentGrid';
import {addImportedMedia, checkpointPlayback, isContinuingPlayback, type ImportedMedia} from './src/media/libraryState';
import {setMiniPlaybackFrame} from './src/media/miniPlaybackStore';
import {nextExplicitEpisodeIndex} from './src/media/playbackQueue';
import {attachReferenceAccess} from './src/media/referenceAccess';
import {AnimeMetadataSheet} from './src/metadata/AnimeMetadataSheet';
import {MetadataProviderModal} from './src/metadata/MetadataProviderModal';
import {MediaServerOverlays} from './src/mediaServer/MediaServerOverlays';
import type {RemoteMediaItem} from './src/mediaServer/mediaServerTypes';
import {isRemotePlaybackMedia} from './src/mediaServer/remotePlaybackSync';
import {useMediaServers} from './src/mediaServer/useMediaServers';
import {useDanmakuSettingsSummary} from './src/danmaku/danmakuBridge';
import {DanmakuSettingsModal} from './src/danmaku/DanmakuSettingsModal';
import {OrvexEdgeBackView} from './src/native/OrvexEdgeBackView';
import {OrvexGlassSurface, OrvexGlassSurfaceProvider} from './src/native/OrvexGlassSurface';
import {OrvexSystemTabs} from './src/native/OrvexSystemTabs';
import {type PlaybackEvent} from './src/native/OrvexVLCPlayer';
import {ThumbnailVisibilityProvider, ThumbnailVisibilityViewport} from './src/native/thumbnailVisibility';
import {MiniPlayerCard} from './src/player/MiniPlayerCard';
import {PlayerPage} from './src/player/PlayerScreen';
import type {PlayerMiniTransportRequest, PlayerPlaybackRequest} from './src/player/playerTypes';
import {downloadBridge} from './src/downloads/downloadBridge';
import type {DownloadTaskSnapshot} from './src/downloads/downloadTypes';
import {ExploreDownloadsTabHost} from './src/screens/ExploreDownloadsScreen';
import {HistoryPage} from './src/screens/HistoryScreen';
import {LibraryPage} from './src/screens/LibraryScreen';
import {SettingsPage} from './src/screens/SettingsScreen';
import {WorkDetailPage} from './src/screens/WorkDetailScreen';
import {resolvePlaybackEndMode} from './src/settings/playerPreferenceStore';
import {getOrvexTheme} from './src/ui/designTokens';
import {ErrorBoundary} from './src/ui/ErrorBoundary';
import {HomeCustomizeMenu} from './src/ui/HomeCustomizeMenu';
import {ImportToast} from './src/ui/ImportToast';
import {LibraryImportMenu} from './src/ui/LibraryImportMenu';
import {styles} from './src/ui/styles';
import {PageHeaderV2, TopActionCapsule} from './src/ui/V2Chrome';

function App() {
  const systemScheme = useColorScheme();
  const dark = systemScheme === 'dark';

  return (
    <SafeAreaProvider>
      <ErrorBoundary dark={dark} title="应用界面暂时遇到问题" actionLabel="重新加载">
        <HomeScreen systemDark={dark} />
      </ErrorBoundary>
    </SafeAreaProvider>
  );
}

function HomeScreen({systemDark}: {systemDark: boolean}) {
  const insets = useSafeAreaInsets();
  const {width, height, fontScale} = useWindowDimensions();
  const portraitPlayer = Platform.OS === 'ios' && !Platform.isPad && height >= width;
  const wide = width >= 760;
  const systemTabs = Platform.OS === 'ios' && !Platform.isPad;
  const nativeSettings = Platform.OS === 'ios';
  const [settingsDepth, setSettingsDepth] = useState(0);
  const [nativeTabInset, setNativeTabInset] = useState(0);
  const [tabBarHeight, setTabBarHeight] = useState(wide ? 48 : 72);
  const [miniPlayerHeight, setMiniPlayerHeight] = useState(56);
  const recentGridLayout = homeRecentGridLayout(width, fontScale);
  const recentCardWidth = recentGridLayout.cardWidth;
  const [tab, setTab] = useState<Tab>('home');
  const [compactLibrary, setCompactLibrary] = useState(false);
  const [libraryWorkView, setLibraryWorkView] = useState(false);
  const pageInset =
    tab === 'library'
      ? libraryPageInset(width)
      : Math.min(48, Math.max(16, width * 0.04));
  const [query, setQuery] = useState('');
  const [onlyUnplayed, setOnlyUnplayed] = useState(false);
  const [homeCustomizeVisible, setHomeCustomizeVisible] = useState(false);
  const homeModulePreferences = useHomeModulePreferences();

  const [playerOpen, setPlayerOpen] = useState(false);
  const playerOpenRef = useRef(false);
  function setPlayerPresentation(open: boolean) {
    playerOpenRef.current = open;
    setPlayerOpen(open);
  }
  const [playbackRequest, setPlaybackRequest] = useState<PlayerPlaybackRequest | null>(null);
  const [miniTransportRequest, setMiniTransportRequest] = useState<PlayerMiniTransportRequest | null>(null);
  const [activePlayerMedia, setActivePlayerMedia] = useState<ImportedMedia | null>(null);

  const queuedEventsRef = useRef<PlaybackEvent[]>([]);
  const currentSessionIdRef = useRef<string | null>(null);
  const latestFrameRef = useRef<PlaybackEvent | null>(null);
  const completedSessionRef = useRef<string | null>(null);
  const observedPlayingRef = useRef<boolean | null>(null);
  const lastPersistAtRef = useRef(0);
  const lastPausedCheckpointKeyRef = useRef<string | null>(null);
  const appForegroundRef = useRef(AppState.currentState !== 'background' && AppState.currentState !== 'inactive');
  const sequenceRef = useRef(0);
  const miniTransportSequenceRef = useRef(0);
  const handlePlaybackEventRef = useRef<(event: PlaybackEvent) => void>(() => {});
  const clearWorkSelectionRef = useRef<() => void>(() => {});

  const prefs = useAppPreferences(() => {
    if (!playerOpenRef.current && activePlayerMedia) closePlayer();
  });

  const catalog = useMediaCatalog({
    isResetEligible: () => !playerOpen && !activePlayerMedia,
    onActiveFolderRemoved: rootId => {
      if (activePlayerMedia?.folderRootId === rootId || playbackRequest?.media.folderRootId === rootId) {
        closePlayer();
      }
    },
    onCatalogResetStart: () => {
      queuedEventsRef.current = [];
      currentSessionIdRef.current = null;
      latestFrameRef.current = null;
      observedPlayingRef.current = null;
      setMiniPlaybackFrame(null);
      setMiniTransportRequest(null);
      clearWorkSelectionRef.current();
    },
    onClearQueuedEvents: () => {
      queuedEventsRef.current = [];
    },
    onReplayQueuedEvents: () => {
      const queued = queuedEventsRef.current.splice(0);
      queued.forEach(event => handlePlaybackEventRef.current(event));
    },
    onHistoryCleared: () => { latestFrameRef.current = null; setMiniPlaybackFrame(null); },
  });

  const metadata = useMetadataCatalog(
    catalog.libraryReady,
    catalog.library.media,
    catalog.availableLibraryMedia,
  );
  const danmaku = useDanmakuSettingsSummary();
  const mediaServers = useMediaServers();
  const [mediaServerModalVisible, setMediaServerModalVisible] = useState(false);
  const [selectedRemoteServerId, setSelectedRemoteServerId] = useState<string | null>(null);
  const [selectedRemoteItem, setSelectedRemoteItem] = useState<RemoteMediaItem | null>(null);
  const openRemoteServerInLibrary = (serverId: string) => { setSelectedRemoteServerId(serverId); setTab('library'); };
  const [libraryFolderRequest, setLibraryFolderRequest] = useState<{rootId: string | null; seq: number} | null>(null);
  const openLibraryWithContext = (ctx?: {folderRootId?: string; onlyUnplayed?: boolean}) => {
    setSelectedRemoteServerId(null); setOnlyUnplayed(Boolean(ctx?.onlyUnplayed));
    setLibraryFolderRequest(prev => ({rootId: ctx?.folderRootId ?? null, seq: (prev?.seq ?? 0) + 1})); setTab('library');
  };
  const [danmakuModalVisible, setDanmakuModalVisible] = useState(false);
  const [exploreSearchRequest, setExploreSearchRequest] = useState<{query: string; seq: number} | null>(null);
  const syncDownloadedRef = useRef(catalog.syncManagedDownloadsFolder);
  syncDownloadedRef.current = catalog.syncManagedDownloadsFolder;
  useEffect(() => downloadBridge.subscribeCompleted(task => {
    syncDownloadedRef.current(task.savePath).catch(() => undefined);
  }), []);
  const {setSelectedWorkKey} = metadata;
  clearWorkSelectionRef.current = () => {
    setSelectedWorkKey(null);
    metadata.setMetadataTarget(null);
  };

  const playbackCallbackEpoch = catalog.catalogEpochRef.current;
  const dark = prefs.appearance === 'system' ? systemDark : prefs.appearance === 'dark';
  const theme = getOrvexTheme(dark);
  const foreground = theme.label;
  const secondary = theme.labelSecondary;
  const accent = theme.accent;

  function checkpointPlaybackBeforeSwitch() {
    const request = playbackRequest;
    const latest = latestFrameRef.current;
    if (
      !request || !latest || latest.type === 'ended' ||
      isRemotePlaybackMedia(request.media) ||
      latest.sessionId !== currentSessionIdRef.current ||
      latest.mediaId !== request.media.id ||
      latest.positionMs === undefined || latest.durationMs === undefined ||
      latest.durationMs <= 0
    ) return;
    catalog.applyHistoryMutation(prev => checkpointPlayback(prev, {
      mediaId: latest.mediaId!,
      positionMs: latest.positionMs!,
      durationMs: latest.durationMs!,
      updatedAtMs: Date.now(),
    }));
  }

  handlePlaybackEventRef.current = event => {
    if (catalog.catalogResetLock.current) return;
    if (!catalog.libraryReadyRef.current || catalog.catalogPublishing.current) {
      queuedEventsRef.current.push(event);
      return;
    }

    if (event.type === 'fileReferenceRequested') {catalog.pickVideoReference(); return;}

    if (event.type === 'imported' && event.mediaId && event.relativePath && event.name) {
      currentSessionIdRef.current = event.sessionId;
      latestFrameRef.current = null;
      observedPlayingRef.current = null;
      setMiniPlaybackFrame(null);
      setMiniTransportRequest(null);
      const media: ImportedMedia = {
        id: event.mediaId,
        relativePath: event.relativePath,
        name: event.name,
        importedAtMs: Date.now(),
      };
      setActivePlayerMedia(media);
      catalog.updateLibrary(addImportedMedia(catalog.libraryRef.current, media));
      return;
    }

    if (event.type === 'controlRequested' && event.controlType === 'replay') {
      if (event.sessionId !== currentSessionIdRef.current || completedSessionRef.current !== event.sessionId ||
          !playbackRequest || playbackRequest.media.id !== event.mediaId) return;
      const requestedPosition = Number(event.controlValue);
      const replayPosition = Number.isFinite(requestedPosition) && requestedPosition >= 0 ? requestedPosition : 0;
      openPlayer(playbackRequest.media, replayPosition, playbackRequest.queue, playbackRequest.queueIndex, true, playbackRequest.queueKind);
      return;
    }

    if (event.type === 'tracks' || event.type === 'fullscreenChanged' ||
        event.type.startsWith('control')) return;

    if (event.sessionId !== currentSessionIdRef.current) return;
    if (!event.mediaId || event.mediaId !== (playbackRequest?.media.id ?? activePlayerMedia?.id)) return;
    // A natural EOF is terminal for this session. Delayed timer/control-close or
    // duplicate EOF events must not overwrite completion or schedule another next.
    if (completedSessionRef.current === event.sessionId) return;
    if (event.type === 'ended') {
      completedSessionRef.current = event.sessionId;
      const priorDuration = catalog.libraryRef.current.history.find(row => row.mediaId === event.mediaId)?.durationMs ?? 0;
      const duration = Number.isFinite(event.durationMs) && (event.durationMs ?? 0) > 0 ? event.durationMs! : priorDuration;
      event = {...event, positionMs: 0, durationMs: duration, isPlaying: false};
    }
    if (event.positionMs === undefined || event.durationMs === undefined) return;

    if (event.type === 'portraitActionRequested' &&
        event.mediaId !== (playbackRequest?.media.id ?? activePlayerMedia?.id)) return;
    if (event.type !== 'portraitActionRequested') {
      if (typeof event.isPlaying === 'boolean') observedPlayingRef.current = event.isPlaying;
      setMiniPlaybackFrame(event);
    }
    if (!Number.isFinite(event.positionMs) || !Number.isFinite(event.durationMs) ||
        event.positionMs < 0 || (event.durationMs <= 0 && event.type !== 'ended')) return;
    latestFrameRef.current = event;
    mediaServers.syncPlaybackEvent(event);

    const ended = event.type === 'ended';
    const pauseKey = event.type === 'paused' ? `${event.sessionId}:${event.mediaId}:${event.positionMs}:${event.durationMs}` : null;
    if (pauseKey && lastPausedCheckpointKeyRef.current === pauseKey) return;
    if (event.type === 'paused') lastPausedCheckpointKeyRef.current = pauseKey;
    else if (event.type === 'progress' || ended) lastPausedCheckpointKeyRef.current = null;
    const isRemote = isRemotePlaybackMedia(playbackRequest?.media) ||
      event.mediaId?.startsWith('emby:') || event.mediaId?.startsWith('jellyfin:');
    const now = Date.now();
    const shouldPersist =
      !isRemote && (ended || event.type === 'paused' || now - lastPersistAtRef.current >= 5000);
    if (!isRemote) {
      const next = checkpointPlayback(catalog.libraryRef.current, {
        mediaId: event.mediaId!,
        positionMs: event.positionMs,
        durationMs: event.durationMs,
        updatedAtMs: now,
        ended,
      });
      catalog.libraryRef.current = next;
      if (shouldPersist) {
        lastPersistAtRef.current = now;
        catalog.setLibrary(next);
        catalog.persistSnapshot(next);
      }
    }

    const queue = playbackRequest?.queue;
    const queueIndex = playbackRequest?.queueIndex;
    const endMode = resolvePlaybackEndMode(prefs.sharedPreferences);
    if (
      ended && event.error !== 'sleepTimerEnded' && playerOpenRef.current && appForegroundRef.current &&
      playbackRequest && playbackRequest.media.id === event.mediaId &&
      currentSessionIdRef.current === event.sessionId
    ) {
      if (endMode === 'singleLoop') {
        openPlayer(playbackRequest.media, 0, playbackRequest.queue, playbackRequest.queueIndex, true, playbackRequest.queueKind);
      } else if (endMode === 'next' && queue && queueIndex !== undefined) {
        const nextIndex = nextExplicitEpisodeIndex(queue, queueIndex);
        if (nextIndex !== null) {
          openPlayer(queue[nextIndex], undefined, queue, nextIndex, true, playbackRequest.queueKind);
        }
      } else if (endMode === 'listLoop') {
        if (queue && queueIndex !== undefined && queue.length > 0) {
          const nextIndex = nextExplicitEpisodeIndex(queue, queueIndex);
          if (nextIndex !== null) {
            openPlayer(queue[nextIndex], undefined, queue, nextIndex, true, playbackRequest.queueKind);
          } else if (queueIndex + 1 < queue.length) {
            openPlayer(queue[queueIndex + 1], undefined, queue, queueIndex + 1, true, playbackRequest.queueKind);
          } else {
            openPlayer(queue[0], 0, queue, 0, true, playbackRequest.queueKind);
          }
        } else {
          openPlayer(playbackRequest.media, 0, playbackRequest.queue, playbackRequest.queueIndex, true, playbackRequest.queueKind);
        }
      }
    }
  };

  React.useEffect(() => {
    const subscription = AppState.addEventListener('change', state => {
      appForegroundRef.current = state === 'active';
      if (catalog.catalogResetLock.current) return;
      if (state === 'active') return;
      const latest = latestFrameRef.current;
      if (!latest?.mediaId || latest.durationMs === undefined || latest.positionMs === undefined) {
        return;
      }
      if (latest.type === 'ended' || completedSessionRef.current === latest.sessionId) return;
      if (latest.mediaId.startsWith('emby:') || latest.mediaId.startsWith('jellyfin:')) return;
      const mediaId = latest.mediaId;
      const positionMs = latest.positionMs;
      const durationMs = latest.durationMs;
      catalog.applyHistoryMutationRef.current(prev => checkpointPlayback(prev, {
        mediaId,
        positionMs,
        durationMs,
        updatedAtMs: Date.now(),
      }));
    });
    return () => subscription.remove();
  }, [catalog.applyHistoryMutationRef, catalog.catalogResetLock]);

  function openPlayer(
    media: ImportedMedia,
    positionMs?: number,
    queue?: ImportedMedia[],
    queueIndex?: number,
    queueMove = false,
    queueKind?: 'folder-directory' | 'collection',
    referenceVerified = false,
  ) {
    if (catalog.catalogResetLock.current) return;
    if (!referenceVerified) catalog.referenceOpenSequence.current += 1;
    if (media.sourceKind && media.sourceKind !== 'remote' && !referenceVerified) {
      const row = catalog.libraryRef.current.media.find(item => item.id === media.id) ?? media;
      const resolved = attachReferenceAccess(row, catalog.libraryRef.current, catalog.folderIndexRef.current, catalog.referenceGrantsRef.current);
      if (resolved.fileGrant && resolved.referenceSourceId) {
        const attempt = ++catalog.referenceOpenSequence.current;
        const epoch = catalog.catalogEpochRef.current;
        const sourceId = resolved.referenceSourceId;
        catalog.serializeCatalog(async () => {
          const inspected = await folderAccess.inspectFileReference(resolved.fileGrant!, resolved.fileIdentity);
          if (attempt !== catalog.referenceOpenSequence.current || epoch !== catalog.catalogEpochRef.current || catalog.catalogResetLock.current) return;
          await saveFileReferenceGrant(sourceId, inspected);
          if (attempt !== catalog.referenceOpenSequence.current || epoch !== catalog.catalogEpochRef.current || catalog.catalogResetLock.current) return;
          catalog.referenceGrantsRef.current = {...catalog.referenceGrantsRef.current, [sourceId]: inspected};
          openPlayer({...resolved, fileGrant: inspected.grant}, positionMs, queue, queueIndex, queueMove, queueKind, true);
        }).catch(() => {
          if (attempt !== catalog.referenceOpenSequence.current || epoch !== catalog.catalogEpochRef.current || catalog.catalogResetLock.current) return;
          if (resolved.folderGrant && resolved.folderPath) {
            openPlayer({...resolved, fileGrant: undefined}, positionMs, queue, queueIndex, queueMove, queueKind, true);
          } else {
            Alert.alert('视频引用暂不可用', '原文件可能已被移动或删除。你可以从媒体库移除此条目，或保留记录后重新授权原文件。', [
              {text: '保留', style: 'cancel'},
              {text: '从媒体库移除', style: 'destructive', onPress: () => {
                if (epoch !== catalog.catalogEpochRef.current || catalog.catalogResetLock.current || !catalog.libraryRef.current.media.some(item => item.id === resolved.id)) return;
                catalog.removeDeadReferenceMedia(resolved.id, sourceId).catch(() => undefined);
              }},
            ]);
          }
        });
        return;
      }
      media = resolved;
    }
    if (media.available === false || (media.sourceKind === 'folder' && !media.folderGrant && !media.fileGrant)) {
      Alert.alert('视频暂不可用', '请重新授权对应的文件夹后再播放。');
      return;
    }
    if (playbackRequest && playbackRequest.media.id !== media.id) {
      checkpointPlaybackBeforeSwitch();
      if (isRemotePlaybackMedia(playbackRequest.media)) {
        mediaServers.endPlaybackSession(playbackRequest.sessionId, latestFrameRef.current?.positionMs);
      }
    }
    const isRemote = isRemotePlaybackMedia(media);
    const previous = isRemote ? undefined : catalog.libraryRef.current.history.find(row => row.mediaId === media.id);
    const resumable = previous && isContinuingPlayback(previous) ? previous : undefined;
    const validQueue = queue && queueIndex !== undefined &&
      queueIndex >= 0 && queueIndex < queue.length &&
      queue[queueIndex]?.id === media.id && queue.length > 1
      ? queue
      : undefined;
    const validQueueIndex = validQueue ? queueIndex : undefined;
    if (positionMs === undefined && resumable && prefs.reopenBehavior === 'ask' && !queueMove) {
      const alertEpoch = catalog.catalogEpochRef.current;
      const reopenWith = (targetPositionMs: number) => {
        if (alertEpoch !== catalog.catalogEpochRef.current || catalog.catalogResetLock.current) return;
        const currentMedia = catalog.libraryRef.current.media.find(item => item.id === media.id);
        if (!currentMedia || currentMedia.available === false) return;
        const activeIds = new Set(catalog.libraryRef.current.media.filter(item => item.available !== false).map(item => item.id));
        const nextQueue = validQueue?.filter(item => activeIds.has(item.id));
        const nextIdx = nextQueue?.findIndex(item => item.id === currentMedia.id);
        openPlayer(
          currentMedia,
          targetPositionMs,
          nextQueue && nextQueue.length > 1 ? nextQueue : undefined,
          nextQueue && nextQueue.length > 1 && nextIdx !== undefined && nextIdx >= 0 ? nextIdx : undefined,
          false,
          queueKind,
        );
      };
      Alert.alert(
        '继续上次进度？',
        `上次播放到 ${formatTime(resumable.positionMs)}。`,
        [
          {text: '取消', style: 'cancel'},
          {text: '从头开始', onPress: () => reopenWith(0)},
          {text: '继续播放', onPress: () => reopenWith(resumable.positionMs)},
        ],
      );
      return;
    }
    const startPositionMs = positionMs ?? (
      resumable && (prefs.reopenBehavior === 'resume' || (queueMove && prefs.reopenBehavior === 'ask'))
        ? resumable.positionMs
        : 0
    );
    sequenceRef.current += 1;
    const sessionId = `${Date.now()}-${sequenceRef.current}`;
    currentSessionIdRef.current = sessionId;
    completedSessionRef.current = null;
    latestFrameRef.current = null;
    observedPlayingRef.current = null;
    setMiniPlaybackFrame(null);
    setMiniTransportRequest(null);
    setActivePlayerMedia(media);
    if (isRemote) mediaServers.beginPlaybackSession(sessionId, media, startPositionMs);
    setPlaybackRequest({
      media,
      positionMs: startPositionMs,
      sessionId,
      ...(validQueue ? {queue: validQueue, queueIndex: validQueueIndex} : {}),
      ...(validQueue && queueKind ? {queueKind} : {}),
    });
    setPlayerPresentation(true);
  }

  function leavePlayer() {
    catalog.referenceOpenSequence.current += 1;
    playerOpenRef.current = false;
    if (!prefs.miniPlayerReady || !prefs.miniPlayerEnabled || !activePlayerMedia) {closePlayer(); return;}
    checkpointPlaybackBeforeSwitch();
    setPlayerPresentation(false);
  }

  function closePlayer() {
    catalog.referenceOpenSequence.current += 1;
    const latest = latestFrameRef.current;
    const activeIsRemote = isRemotePlaybackMedia(activePlayerMedia) || isRemotePlaybackMedia(playbackRequest?.media);
    if (activeIsRemote) {
      mediaServers.endPlaybackSession(currentSessionIdRef.current, latest?.positionMs);
    } else if (latest?.type !== 'ended' && latest?.mediaId && latest.durationMs && latest.positionMs !== undefined) {
      const mediaId = latest.mediaId;
      const positionMs = latest.positionMs;
      const durationMs = latest.durationMs;
      catalog.applyHistoryMutation(prev =>
        checkpointPlayback(prev, {
          mediaId,
          positionMs,
          durationMs,
          updatedAtMs: Date.now(),
        }),
      );
    }
    currentSessionIdRef.current = null;
    latestFrameRef.current = null;
    observedPlayingRef.current = null;
    setMiniPlaybackFrame(null);
    setPlayerPresentation(false);
    setPlaybackRequest(null);
    setMiniTransportRequest(null);
    setActivePlayerMedia(null);
  }

  function toggleMiniPlayerPlayback() {
    const sessionId = currentSessionIdRef.current;
    if (!activePlayerMedia || !sessionId ||
        (playbackRequest && sessionId !== playbackRequest.sessionId)) return;
    miniTransportSequenceRef.current += 1;
    setMiniTransportRequest({
      id: miniTransportSequenceRef.current,
      sessionId,
      playing: observedPlayingRef.current !== true,
    });
  }

  async function playDownloadedTask(task: DownloadTaskSnapshot) {
    const doneVideo = task.files.find(f => f.isVideo && f.progress >= 0.999);
    const hintPath = doneVideo?.path ? `${task.savePath.replace(/\/$/, '')}/${doneVideo.path.replace(/^\//, '')}` : task.savePath;
    const item = await catalog.syncManagedDownloadsFolder(hintPath);
    if (item) { openPlayer(item, undefined, undefined, undefined, false, item.folderRootId ? 'folder-directory' : undefined); return; }
    Alert.alert('未找到可播放视频', '已刷新下载目录，请确认任务包含有效视频文件后从媒体库播放。');
  }

  const homeModel = useMemo(
    () => buildHomeViewModel(catalog.availableLibraryMedia, catalog.library.history, metadata.metadataSnapshot.state.records, prefs.showContinue),
    [catalog.availableLibraryMedia, catalog.library.history, metadata.metadataSnapshot.state.records, prefs.showContinue],
  );
  const floatingPlayerVisible = Boolean(prefs.miniPlayerEnabled && activePlayerMedia && !playerOpen);
  const tabOccupiedInset = systemTabs ? (nativeTabInset || insets.bottom + 64) : Math.max(insets.bottom, 12) + tabBarHeight;
  const bottomOverlayInset = playerOpen ? 0 : tabOccupiedInset + (floatingPlayerVisible ? miniPlayerHeight + 10 : 0);
  const workEdgeEnabled = portraitPlayer && Boolean(metadata.selectedWork) && !playerOpen &&
    metadata.metadataTarget === null && !homeCustomizeVisible;
  const edgeIdentity = JSON.stringify([tab, metadata.selectedWork?.key ?? null, workEdgeEnabled]);
  const [edgeVisit, setEdgeVisit] = useState(() => ({identity: edgeIdentity, sequence: 1}));
  if (edgeVisit.identity !== edgeIdentity) {
    setEdgeVisit(prev => prev.identity === edgeIdentity ? prev : {identity: edgeIdentity, sequence: prev.sequence + 1});
  }
  const edgeToken = `work-visit-${edgeVisit.sequence}`;
  const edgeRoute = useRef({token: edgeToken, enabled: workEdgeEnabled, workKey: metadata.selectedWork?.key ?? null, lastGesture: 0});
  useLayoutEffect(() => {
    const prev = edgeRoute.current;
    edgeRoute.current = {
      token: edgeToken,
      enabled: workEdgeEnabled,
      workKey: metadata.selectedWork?.key ?? null,
      lastGesture: prev.token === edgeToken ? prev.lastGesture : 0,
    };
  }, [edgeToken, metadata.selectedWork?.key, workEdgeEnabled]);
  const returnFromWork = (expectedKey = metadata.selectedWorkKey) =>
    metadata.setSelectedWorkKey(current => current === expectedKey ? null : current);
  const playerEdgeEnabled = portraitPlayer && playerOpen && Boolean(activePlayerMedia);
  const sourceHiddenForPlayer = playerOpen && !playerEdgeEnabled;
  const exitBottomInset = tabOccupiedInset + (prefs.miniPlayerEnabled && activePlayerMedia ? miniPlayerHeight + 10 : 0);
  const sourceBottomInset = playerEdgeEnabled ? exitBottomInset : bottomOverlayInset;
  const rootInactive = Boolean(metadata.selectedWork) || playerOpen;
  const rootSourceBottomInset = playerEdgeEnabled ? exitBottomInset : playerOpen ? 0 : bottomOverlayInset;
  const playerEdgeIdentity = JSON.stringify([playbackRequest?.sessionId ?? currentSessionIdRef.current, playerEdgeEnabled]);
  const [playerEdgeVisit, setPlayerEdgeVisit] = useState(() => ({identity: playerEdgeIdentity, sequence: 1}));
  if (playerEdgeVisit.identity !== playerEdgeIdentity) {
    setPlayerEdgeVisit(prev => prev.identity === playerEdgeIdentity ? prev : {identity: playerEdgeIdentity, sequence: prev.sequence + 1});
  }

  return (
    <OrvexGlassSurfaceProvider
      dark={dark}
      reduceTransparency={prefs.reduceTransparency || prefs.systemReduceTransparency}
    >
      <ThumbnailVisibilityProvider>
        <View style={[styles.screen, {backgroundColor: theme.canvas}]}>
          <StatusBar barStyle={dark || (playerOpen && portraitPlayer) ? 'light-content' : 'dark-content'} />
          <View
            testID="tab-root-edge-backdrop"
            style={styles.tabRootLayer}
            nativeID="orvex-player-edge-backdrop"
            collapsable={false}
            pointerEvents={rootInactive ? 'none' : 'auto'}
            accessibilityElementsHidden={rootInactive}
            importantForAccessibility={rootInactive ? 'no-hide-descendants' : 'auto'}
          >
            <ThumbnailVisibilityViewport
              root={!(nativeSettings && tab === 'settings')}
              rootBottomInset={rootSourceBottomInset}
              pointerEvents={rootInactive ? 'none' : 'auto'}
              accessibilityElementsHidden={rootInactive}
              importantForAccessibility={rootInactive ? 'no-hide-descendants' : 'auto'}
              style={[styles.tabContentLayer, sourceHiddenForPlayer && styles.tabContentLayerHidden]}
              contentContainerStyle={[
                styles.content,
                {
                  paddingTop:
                    wide && !sourceHiddenForPlayer
                      ? Math.max(insets.top, 44)
                      : !sourceHiddenForPlayer
                        ? Math.max(insets.top, Platform.OS === 'ios' && !Platform.isPad ? 54 : 18) + 10
                        : Math.max(insets.top, 18),
                  paddingBottom: sourceHiddenForPlayer
                    ? Math.max(insets.bottom, 28)
                    : rootSourceBottomInset + 24,
                  paddingHorizontal: pageInset,
                },
                nativeSettings && tab === 'settings' ? styles.nativeSettingsContent : null,
              ]}
              showsVerticalScrollIndicator={false}
            >
              {!(nativeSettings && tab === 'settings') && tab !== 'explore' ? (
                tab === 'home' ? (
                  <PageHeaderV2
                    title="Orvex"
                    titleTestID="home-page-title"
                    subtitle={formatHomeDateSubtitle()}
                    dark={dark}
                    right={
                      <TopActionCapsule
                        dark={dark}
                        items={[
                          {
                            key: 'search',
                            label: '搜索媒体库',
                            symbolName: 'magnifyingglass',
                            tintHex: foreground,
                            onPress: () => setTab('library'),
                          },
                          {
                            key: 'customize',
                            label: '自定义首页',
                            customSlot: (
                              <HomeCustomizeMenu
                                embedded
                                dark={dark}
                                tintColor={foreground}
                                modules={homeModulePreferences.modules}
                                loaded={homeModulePreferences.loaded}
                                onToggleModule={id => {
                                  const next = homeModulePreferences.modules.map(item =>
                                    item.id === id ? {...item, visible: !item.visible} : item,
                                  );
                                  homeModulePreferences.update(next);
                                }}
                                onOpenSheet={() => setHomeCustomizeVisible(true)}
                              />
                            ),
                          },
                          {
                            key: 'import',
                            label: '导入媒体',
                            customSlot: (
                              <View testID="home-import-menu">
                                <LibraryImportMenu
                                  embedded
                                  dark={dark}
                                  tintColor={foreground}
                                  onImportVideo={() => {catalog.pickVideoReference();}}
                                  onImportFolder={catalog.addFolderRoot}
                                  onManageMediaServers={() => setMediaServerModalVisible(true)}
                                />
                              </View>
                            ),
                          },
                        ]}
                      />
                    }
                  />
                ) : tab === 'library' ? (
                  <PageHeaderV2
                    title="媒体库"
                    titleTestID="library-page-title"
                    subtitle={catalog.libraryReady ? `${metadata.currentWorks.length} 部作品 · ${catalog.availableLibraryMedia.length} 个视频` : '正在读取媒体库…'}
                    dark={dark}
                    right={
                      !sourceHiddenForPlayer ? (
                        <View testID="library-import-menu" style={styles.homeActions}>
                          <LibraryImportMenu
                            dark={dark}
                            tintColor={foreground}
                            onImportVideo={() => {catalog.pickVideoReference();}}
                            onImportFolder={catalog.addFolderRoot}
                            onManageMediaServers={() => setMediaServerModalVisible(true)}
                          />
                        </View>
                      ) : null
                    }
                  />
                ) : tab === 'history' ? (
                  <PageHeaderV2
                    title="播放记录"
                    titleTestID="history-page-title"
                    subtitle={`${catalog.library.history.length} 条记录`}
                    dark={dark}
                    right={
                      <TopActionCapsule
                        dark={dark}
                        items={[
                          {
                            key: 'clear-history',
                            label: '清空播放记录',
                            symbolName: 'trash',
                            tintHex: foreground,
                            disabled: !catalog.libraryReady || catalog.library.history.length === 0,
                            onPress: catalog.confirmClearHistory,
                          },
                        ]}
                      />
                    }
                  />
                ) : (
                  <PageHeaderV2 title="设置" titleTestID="settings-page-title" dark={dark} />
                )
              ) : null}

              {tab === 'home' ? (
                <HomePage
                  customizeVisible={homeCustomizeVisible}
                  onCloseCustomize={() => setHomeCustomizeVisible(false)}
                  modulePreferences={homeModulePreferences}
                  viewModel={homeModel}
                  dark={dark}
                  foreground={foreground}
                  secondary={secondary}
                  accent={accent}
                  wide={wide}
                  recentCardWidth={recentCardWidth}
                  recentGridGap={recentGridLayout.gap}
                  onOpenPlayer={() => {catalog.pickVideoReference();}}
                  onOpenLibrary={openLibraryWithContext}
                  onOpenHistory={() => setTab('history')}
                  history={catalog.library.history}
                  media={catalog.availableLibraryMedia}
                  libraryReady={catalog.libraryReady}
                  showContinue={prefs.showContinue}
                  folderRoots={catalog.folderIndex.roots}
                  folderEntries={catalog.joinedFolderEntries}
                  onReauthorizeFolderRoot={catalog.reauthorizeFolderRoot}
                  mediaServers={mediaServers.servers} mediaServerRuntimeById={mediaServers.runtimeById} remoteResumeItems={mediaServers.resumeItems}
                  onSelectRemoteItem={setSelectedRemoteItem} onResumeRemoteItem={item => { mediaServers.resolveTreeResumeMedia(item).then(m => { if (m) openPlayer(m, item.positionMs); }).catch(() => undefined); }} onOpenRemoteServerInLibrary={openRemoteServerInLibrary}
                  mediaServerCount={mediaServers.servers.filter(s => s.enabled).length} onOpenMediaServers={() => setMediaServerModalVisible(true)}
                  onResume={item => {
                    if (
                      activePlayerMedia?.id === item.id &&
                      currentSessionIdRef.current === playbackRequest?.sessionId
                    ) {
                      setPlayerPresentation(true);
                      if (observedPlayingRef.current !== true) {
                        toggleMiniPlayerPlayback();
                      }
                      return;
                    }
                    openPlayer(item, homeModel.continuing.find(row => row.media.id === item.id)?.record.positionMs ?? 0);
                  }}
                  onPlayMedia={(item, queue, queueIndex) => openPlayer(item, undefined, queue, queueIndex, false, queue ? 'collection' : undefined)}
                  metadataRecords={metadata.metadataSnapshot.state.records}
                  onOpenMetadata={items => metadata.openMetadata(items)}
                  onOpenAnimeWork={workKey => {
                    const normalizedKey = workKey.startsWith('media:') ? `file:${workKey.slice('media:'.length)}` : workKey;
                    const matched = metadata.currentWorks.find(work => work.key === workKey || work.key === normalizedKey);
                    if (matched) metadata.setSelectedWorkKey(matched.key);
                  }}
                  storageIssue={catalog.storageIssue}
                />
              ) : tab === 'library' ? (
                <LibraryPage
                  dark={dark}
                  foreground={foreground}
                  secondary={secondary}
                  accent={accent}
                  width={width}
                  query={query}
                  onQueryChange={setQuery}
                  folderRoots={catalog.folderIndex.roots}
                  folderEntries={catalog.joinedFolderEntries}
                  folderBusy={catalog.folderBusy}
                  folderScanProgress={catalog.folderScanProgress}
                  folderIssue={catalog.folderIssue}
                  onCancelFolderScan={catalog.cancelFolderScan}
                  onScanFolderRoot={catalog.scanFolderRoot}
                  onReauthorizeFolderRoot={catalog.reauthorizeFolderRoot}
                  mediaServers={mediaServers.servers} mediaServerViewsById={mediaServers.viewsByServerId} mediaServerRuntimeById={mediaServers.runtimeById} mediaServerClient={mediaServers.client} openListClient={mediaServers.openListClient} webdavClient={mediaServers.webdavClient} thunderClient={mediaServers.thunderClient} onReauthorizeThunder={mediaServers.reauthorizeThunderServer} onPlayRemote={(m, pos, q, idx) => openPlayer(m, pos, q, idx)}
                  selectedRemoteServerId={selectedRemoteServerId} onSelectRemoteServerId={setSelectedRemoteServerId} onSelectRemoteItem={setSelectedRemoteItem} onOpenMediaServers={() => setMediaServerModalVisible(true)}
                  onRemoveFolderRoot={catalog.removeFolderRoot}
                  media={catalog.availableLibraryMedia}
                  works={metadata.currentWorks}
                  history={catalog.library.history}
                  onlyUnplayed={onlyUnplayed}
                  onOnlyUnplayedChange={setOnlyUnplayed}
                  compactLibrary={compactLibrary}
                  onCompactLibraryChange={setCompactLibrary}
                  workView={libraryWorkView}
                  onWorkViewChange={setLibraryWorkView}
                  onOpenWork={work => metadata.setSelectedWorkKey(work.key)}
                  sortField={prefs.librarySort.field}
                  sortDescending={prefs.librarySort.descending}
                  onSortFieldChange={field => {
                    if (field === prefs.librarySort.field) return;
                    prefs.changeLibrarySort({field, descending: field === 'added'});
                  }}
                  onSortDirectionChange={() => prefs.changeLibrarySort({
                    ...prefs.librarySort,
                    descending: !prefs.librarySort.descending,
                  })}
                  onPlayMedia={(item, queue, queueIndex) => openPlayer(item, undefined, queue, queueIndex, false, queue ? 'folder-directory' : undefined)}
                  libraryReady={catalog.libraryReady}
                  onOpenMetadata={items => metadata.openMetadata(items)}
                  metadataRecords={metadata.metadataSnapshot.state.records}
                  folderContextRequest={libraryFolderRequest}
                />
              ) : tab === 'explore' ? (
                <ExploreDownloadsTabHost
                  dark={dark}
                  foreground={foreground}
                  secondary={secondary}
                  accent={accent}
                  wide={wide}
                  initialSearchRequest={exploreSearchRequest}
                  onConsumeSearchRequest={() => setExploreSearchRequest(null)}
                  onPlayDownloadedTask={task => {playDownloadedTask(task).catch(() => undefined);}}
                />
              ) : tab === 'history' ? (
                <HistoryPage
                  dark={dark}
                  foreground={foreground}
                  secondary={secondary}
                  accent={accent}
                  width={width}
                  wide={wide}
                  onOpenLibrary={openLibraryWithContext}
                  media={catalog.libraryMediaWithFolderGrants}
                  history={catalog.library.history}
                  onPlayMedia={(item, positionMs) => openPlayer(item, positionMs)}
                  onRemoveHistoryItem={mediaId => catalog.applyHistoryMutation(prev => ({...prev, history: prev.history.filter(row => row.mediaId !== mediaId)}))}
                  libraryReady={catalog.libraryReady}
                />
              ) : (
                <ErrorBoundary dark={dark} title="设置页面遇到问题" actionLabel="返回首页" onRecover={() => { setSettingsDepth(0); setTab('home'); }}>
                  <SettingsPage
                    nativeSettings={nativeSettings}
                    onDetailChange={setSettingsDepth}
                    bottomInset={rootSourceBottomInset}
                    detailBottomInset={floatingPlayerVisible ? bottomOverlayInset : 0}
                    dark={dark}
                    foreground={foreground}
                    secondary={secondary}
                    accent={accent}
                    appearance={prefs.appearance}
                    onAppearanceChange={prefs.changeAppearance}
                    appearanceIssue={prefs.appearanceIssue}
                    reduceTransparency={prefs.reduceTransparency}
                    systemReduceTransparency={prefs.systemReduceTransparency}
                    transparencyPreferenceIssue={prefs.transparencyPreferenceIssue}
                    onReduceTransparencyChange={prefs.changeReduceTransparency}
                    showContinue={prefs.showContinue}
                    onShowContinueChange={prefs.changeShowContinue}
                    onReopenBehaviorChange={prefs.changeReopenBehavior}
                    onAutoNextChange={prefs.changeAutoNext}
                    miniPlayerEnabled={prefs.miniPlayerEnabled}
                    miniPlayerReady={prefs.miniPlayerReady}
                    miniPlayerIssue={prefs.miniPlayerIssue}
                    onMiniPlayerEnabledChange={prefs.changeMiniPlayerEnabled}
                    onTouchGesturesChange={prefs.changeTouchGestures}
                    homePreferenceIssue={prefs.homePreferenceIssue}
                    metadataSnapshot={metadata.metadataSnapshot}
                    metadataReady={metadata.metadataReady}
                    metadataInitError={metadata.metadataInitError}
                    metadataProviderSummary={metadata.providerSummary}
                    onOpenMetadataProviders={() => metadata.setProviderModalVisible(true)}
                    danmakuSummary={danmaku.summary}
                    onOpenDanmakuSettings={() => setDanmakuModalVisible(true)}
                    onResetCatalog={catalog.confirmCatalogReset}
                    resetCatalogDisabled={catalog.catalogResetBusy || playerOpen || Boolean(activePlayerMedia) || catalog.folderBusy}
                    resetCatalogMessage={catalog.catalogResetMessage}
                    onRetryMetadataInitialization={() => metadata.setMetadataInitAttempt(value => value + 1)}
                    onAutomaticMetadataChange={enabled => metadata.metadataController.setAutomatic(enabled).catch(() => undefined)}
                    onRetryMetadata={() => metadata.metadataController.retryFailed().catch(() => undefined)}
                  />
                </ErrorBoundary>
              )}
            </ThumbnailVisibilityViewport>
          </View>

          {metadata.selectedWork ? (
            <OrvexEdgeBackView
              key={metadata.selectedWork.key}
              testID="work-detail-edge-host"
              nativeID="orvex-work-detail-surface"
              collapsable={false}
              style={[
                styles.workDetailOverlay,
                dark ? styles.workDetailOverlayDark : styles.workDetailOverlayLight,
                sourceHiddenForPlayer && styles.tabContentLayerHidden,
              ]}
              pointerEvents={playerOpen ? 'none' : 'auto'}
              accessibilityElementsHidden={playerOpen}
              importantForAccessibility={playerOpen ? 'no-hide-descendants' : 'auto'}
              enabled={workEdgeEnabled}
              edgeBackdropNativeId={workEdgeEnabled ? 'orvex-player-edge-backdrop' : undefined}
              routeToken={edgeToken}
              excludedBottomInset={bottomOverlayInset}
              onBack={event => {
                const route = edgeRoute.current;
                if (!route.enabled || !route.workKey || event.routeToken !== route.token ||
                    !Number.isSafeInteger(event.gestureId) || event.gestureId <= route.lastGesture) return;
                route.lastGesture = event.gestureId;
                returnFromWork(route.workKey);
              }}
            >
              <ThumbnailVisibilityViewport
                scrollable
                style={styles.tabContentLayer}
                contentContainerStyle={[
                  styles.content,
                  styles.contentFullWidthFlush,
                  {paddingBottom: sourceHiddenForPlayer ? Math.max(insets.bottom, 28) : sourceBottomInset + 24},
                ]}
                showsVerticalScrollIndicator={false}
              >
                <WorkDetailPage
                  work={metadata.selectedWork}
                  dark={dark}
                  foreground={foreground}
                  secondary={secondary}
                  accent={accent}
                  wide={wide}
                  pageInset={pageInset}
                  history={catalog.library.history}
                  folderRoots={catalog.folderIndex.roots}
                  onPlayMedia={(item, queue, explicitPosMs) => openPlayer(item, prefs.reopenBehavior === 'restart' ? explicitPosMs : undefined, queue, queue?.findIndex(row => row.id === item.id), false, queue ? 'collection' : undefined)}
                  onOpenMetadata={items => metadata.openMetadata(items)}
                  onOpenProviderSettings={() => metadata.setProviderModalVisible(true)}
                  onSearchResources={title => {
                    metadata.setSelectedWorkKey(null);
                    setExploreSearchRequest(prev => ({query: title, seq: (prev?.seq ?? 0) + 1}));
                    setTab('explore');
                  }}
                  metadataRecords={metadata.metadataSnapshot.state.records}
                />
              </ThumbnailVisibilityViewport>
              <View
                pointerEvents="box-none"
                style={[
                  styles.workDetailFloatingBar,
                  wide ? styles.workDetailFloatingBarWide : {top: Math.max(insets.top + 8, 54)},
                  {left: pageInset, right: pageInset},
                ]}
              >
                <TopActionCapsule
                  dark={dark}
                  clearOnMedia
                  items={[
                    {
                      key: 'back',
                      label: playerOpen ? '返回作品列表' : '返回',
                      symbolName: 'chevron.left',
                      onPress: () => returnFromWork(),
                    },
                  ]}
                />
                <TopActionCapsule
                  dark={dark}
                  clearOnMedia
                  items={[
                    {
                      key: 'metadata',
                      label: `查看或更正 ${metadata.selectedWork.title} 番剧资料`,
                      symbolName: 'sparkles',
                      onPress: () => metadata.openMetadata(metadata.selectedWork!.files),
                    },
                  ]}
                />
              </View>
            </OrvexEdgeBackView>
          ) : null}

          {playerOpen || activePlayerMedia ? (
            <ThumbnailVisibilityProvider>
              <OrvexEdgeBackView
                testID="player-edge-back-host"
                enabled={playerEdgeEnabled}
                playerClose
                glassVisible={playerOpen}
                edgeBackdropNativeId={playerEdgeEnabled ? (metadata.selectedWork ? 'orvex-work-detail-surface' : 'orvex-player-edge-backdrop') : undefined}
                routeToken={`player-visit-${playerEdgeVisit.sequence}`}
                excludedBottomInset={0}
                onBack={() => { /* Native playerClose must use requestPortraitClose, never generic navigation. */ }}
                nativeID="orvex-player-projection-surface"
                collapsable={false}
                pointerEvents={playerOpen ? 'auto' : 'none'}
                accessibilityElementsHidden={!playerOpen}
                style={[
                  styles.playerOverlay,
                  {backgroundColor: theme.canvas},
                  playerOpen ? styles.playerOverlayVisible : styles.playerOverlayHidden,
                ]}
              >
                {portraitPlayer ? <View pointerEvents="none" accessible={false} testID="portrait-black-safe-area" style={[styles.portraitBlackSafeArea, {height: insets.top}]} /> : null}
                <ThumbnailVisibilityViewport
                  testID="player-scroll-viewport"
                  root
                  nativeID="orvex-player-projection-scroll"
                  collapsable={false}
                  scrollable
                  style={styles.playerOverlayViewport}
                  contentContainerStyle={[
                    styles.content,
                    {
                      paddingTop: portraitPlayer ? insets.top : Math.max(insets.top, 18),
                      paddingBottom: Math.max(insets.bottom, 28),
                      paddingHorizontal: pageInset,
                    },
                    portraitPlayer && styles.portraitViewportContent,
                  ]}
                  showsVerticalScrollIndicator={false}
                >
                  {!portraitPlayer ? (
                    <>
                      <View style={styles.playerOverlayHeader}>
                        <Text numberOfLines={1} style={[styles.playerDetailTitle, {color: foreground}]}>
                          {activePlayerMedia ? animeDisplayTitle(activePlayerMedia.name) : '播放器'}
                        </Text>
                        <HeaderAction
                          symbolName="xmark"
                          label="关闭视频"
                          tintHex={secondary}
                          onPress={leavePlayer}
                        />
                      </View>
                      <View style={styles.pageHeading}>
                        <View style={styles.playerPageActions}>
                          <Pressable
                            accessibilityRole="button"
                            accessibilityLabel="返回"
                            onPress={leavePlayer}
                            style={styles.backButton}
                          >
                            <Text style={[styles.backLabel, {color: accent}]}>‹ 返回</Text>
                          </Pressable>
                        </View>
                      </View>
                    </>
                  ) : null}
                  <ErrorBoundary dark={dark} title="播放器遇到意外错误" actionLabel="关闭播放器" onError={checkpointPlaybackBeforeSwitch} onRecover={closePlayer}>
                    <PlayerPage
                      portraitChrome={portraitPlayer}
                      onClose={leavePlayer}
                      dark={dark}
                      foreground={foreground}
                      secondary={secondary}
                      accent={accent}
                      wide={wide}
                      screenWidth={width}
                      request={playbackRequest}
                      folderRoots={catalog.folderIndex.roots}
                      folderEntries={catalog.joinedFolderEntries}
                      mediaCatalog={catalog.libraryMediaWithFolderGrants}
                      metadataRecords={metadata.metadataSnapshot.state.records}
                      history={catalog.library.history}
                      playerVisible={playerOpen}
                      touchGestures={prefs.touchGestures}
                      miniTransportRequest={miniTransportRequest}
                      reduceTransparency={prefs.reduceTransparency || prefs.systemReduceTransparency}
                      opaqueColor={dark ? '#151C28' : '#FFFFFF'}
                      danmakuEnabled={danmaku.state.enabled}
                      danmakuAreaRatio={danmaku.state.areaRatio}
                      onOpenDanmakuSettings={() => setDanmakuModalVisible(true)}
                      onRefreshDanmakuState={danmaku.reload}
                      onQueueSelect={index => {
                        const request = playbackRequest;
                        if (!request?.queue) return;
                        if (index < 0 || index >= request.queue.length || index === request.queueIndex) return;
                        const currentQueue = request.queue.map(item => attachReferenceAccess(item, catalog.libraryRef.current,
                          catalog.folderIndexRef.current, catalog.referenceGrantsRef.current));
                        openPlayer(currentQueue[index], undefined, currentQueue, index, true, request.queueKind);
                      }}
                      onBrowseOpen={(item, queue, queueIndex, queueKind) =>
                        openPlayer(item, undefined, queue, queueIndex, true, queueKind)
                      }
                      onAutoMiniWindowChange={prefs.changeMiniPlayerEnabled}
                      onPlaybackEvent={event => {if (playbackCallbackEpoch === catalog.catalogEpochRef.current) handlePlaybackEventRef.current(event);}}
                    />
                  </ErrorBoundary>
                </ThumbnailVisibilityViewport>
              </OrvexEdgeBackView>
            </ThumbnailVisibilityProvider>
          ) : null}

          {systemTabs ? (
            <OrvexSystemTabs
              testID="native-bottom-tab-bar"
              style={styles.nativeTabsOverlay}
              items={APP_TABS}
              selected={tab}
              hidden={playerOpen || (tab === 'settings' && settingsDepth > 0)}
              dark={dark}
              accent={accent}
              onBottomInset={setNativeTabInset}
              onSelect={id => { setSettingsDepth(0); setSelectedWorkKey(null); setTab(id as Tab); }}
            />
          ) : !playerOpen && !(nativeSettings && tab === 'settings' && settingsDepth > 0) ? (
            <View
              testID="bottom-tab-bar"
              onLayout={event => setTabBarHeight(event.nativeEvent.layout.height)}
              style={[
                styles.tabBarPosition,
                {
                  bottom: Math.max(insets.bottom, 12),
                  width: Math.min(width - 32, wide ? 540 : 620),
                },
              ]}
            >
              <View style={[styles.tabBar, wide && styles.tabBarWide]}>
                <OrvexGlassSurface style={StyleSheet.absoluteFill} />
                {APP_TABS.map(item => (
                  <TabButton
                    key={item.id}
                    item={item}
                    selected={tab === item.id}
                    dark={dark}
                    foreground={foreground}
                    accent={accent}
                    wide={wide}
                    largeText={fontScale >= 1.5 && !wide}
                    onPress={() => {
                      setSettingsDepth(0);
                      setSelectedWorkKey(null);
                      setTab(item.id);
                    }}
                  />
                ))}
              </View>
            </View>
          ) : null}
          {activePlayerMedia && floatingPlayerVisible ? (
            <View
              testID="mini-player-overlay"
              onLayout={event => setMiniPlayerHeight(event.nativeEvent.layout.height)}
              style={[
                styles.miniPlayerPosition,
                !dark && styles.miniPlayerShadowLight,
                wide
                  ? [
                      styles.miniPlayerPositionWide,
                      {
                        bottom: width >= 1280 ? Math.max(insets.bottom, 16) : tabOccupiedInset + 10,
                        width: Math.min(width - 64, 380),
                      },
                    ]
                  : {
                      bottom: tabOccupiedInset + 10,
                      width: Math.min(width - 32, 620),
                    },
              ]}
            >
              <MiniPlayerCard
                media={activePlayerMedia}
                dark={dark}
                foreground={foreground}
                secondary={secondary}
                accent={accent}
                sessionId={currentSessionIdRef.current}
                onExpand={() => setPlayerPresentation(true)}
                onTogglePlayback={toggleMiniPlayerPlayback}
                onClose={closePlayer}
              />
            </View>
          ) : null}
          {catalog.importToast ? (
            <ImportToast
              counts={catalog.importToast}
              bottom={Math.max(bottomOverlayInset, insets.bottom) + 8}
              foreground={foreground}
              secondary={secondary}
              onExpire={catalog.expireImportToast}
            />
          ) : null}
          <ErrorBoundary dark={dark} title="资料面板遇到问题" actionLabel="关闭" onRecover={() => metadata.setMetadataTarget(null)}>
            <AnimeMetadataSheet visible={metadata.metadataTarget !== null} media={metadata.metadataTarget ?? []} records={metadata.metadataSnapshot.state.records} controller={metadata.metadataController} dark={dark} foreground={foreground} secondary={secondary} accent={accent} onClose={() => metadata.setMetadataTarget(null)} />
          </ErrorBoundary>
          <ErrorBoundary dark={dark} title="数据源设置遇到问题" actionLabel="关闭" onRecover={() => metadata.setProviderModalVisible(false)}>
            <MetadataProviderModal visible={metadata.providerModalVisible} dark={dark} foreground={foreground} secondary={secondary} accent={accent} onClose={() => metadata.setProviderModalVisible(false)} />
          </ErrorBoundary>
          <ErrorBoundary dark={dark} title="弹幕设置遇到问题" actionLabel="关闭" onRecover={() => setDanmakuModalVisible(false)}>
            <DanmakuSettingsModal visible={danmakuModalVisible} dark={dark} foreground={foreground} secondary={secondary} accent={accent} onClose={() => { setDanmakuModalVisible(false); danmaku.reload(); }} />
          </ErrorBoundary>
          <MediaServerOverlays mediaServers={mediaServers} modalVisible={mediaServerModalVisible} onCloseModal={() => setMediaServerModalVisible(false)} selectedItem={selectedRemoteItem} onCloseItem={() => setSelectedRemoteItem(null)} onPlayRemote={(m, pos, q, idx) => openPlayer(m, pos, q, idx)} dark={dark} foreground={foreground} secondary={secondary} accent={accent} />
        </View>
      </ThumbnailVisibilityProvider>
    </OrvexGlassSurfaceProvider>
  );
}

export default App;
