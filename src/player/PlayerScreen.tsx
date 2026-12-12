import React, {useCallback, useEffect, useMemo, useRef, useState, useSyncExternalStore} from 'react';
import {Modal, Pressable, ScrollView, StyleSheet, Text, View} from 'react-native';

import {useDLNACastState} from '../cast/dlnaCastBridge';
import {animeDisplayTitle, parseAnimeFilename} from '../media/animeFilename';
import {formatTime} from '../media/displayFormat';
import type {FolderEntryV1, FolderRootV1} from '../media/folderLibrary';
import type {ImportedMedia, LibraryStateV1} from '../media/libraryState';
import {playerBrowserMediaTitle} from '../media/playerBrowserFilter';
import type {AnimeMetadataRecord} from '../metadata/animeModels';
import {buildAnimeLibraryWorks, getConfirmedAnimeSubject} from '../metadata/metadataLibrary';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {OrvexVLCPlayer, type PlaybackEvent} from '../native/OrvexVLCPlayer';
import {
  getPlayerPreferencesSnapshot,
  type PlaybackEndMode,
  type PlaybackRate,
  type PlayerPreferences,
  PLAYBACK_RATES,
  subscribePlayerPreferences,
  updatePlayerPreferences,
  type VideoFit,
} from '../settings/playerPreferenceStore';
import {
  loadSubtitleDelayPreference,
  normalizeSubtitleDelaySeconds,
  saveSubtitleDelayPreference,
} from '../settings/subtitleDelayPreferenceStore';
import {useAISubtitleSettings} from '../settings/useAISubtitleSettings';
import {
  SubtitleDirectoryController,
  subtitleDirectoryContextKey,
  type SubtitleScanOptions,
} from '../subtitles/subtitleDirectoryController';
import {onSubtitleDirectoryAuthorizationRevoked} from '../subtitles/subtitleDirectoryTrustStore';
import {styles} from '../ui/styles';
import {PlayerAdvancedSheet} from './PlayerAdvancedSheet';
import {formatBytes, PlayerAdvancedContainer} from './PlayerControlsChrome';
import {PlayerFolderBrowser} from './PlayerFolderBrowser';
import {PlayerSubtitleSheet} from './PlayerSubtitleSheet';
import type {PlayerMiniTransportRequest, PlayerPlaybackRequest, PlayerTracksSnapshot} from './playerTypes';

export type PlayerPageProps = {
  portraitChrome: boolean;
  onClose: () => void;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  wide: boolean;
  screenWidth: number;
  folderRoots: FolderRootV1[];
  folderEntries: FolderEntryV1[];
  mediaCatalog: ImportedMedia[];
  metadataRecords: Record<string, AnimeMetadataRecord>;
  history: LibraryStateV1['history'];
  playerVisible: boolean;
  touchGestures: boolean;
  miniTransportRequest: PlayerMiniTransportRequest | null;
  request: PlayerPlaybackRequest | null;
  reduceTransparency: boolean;
  opaqueColor: string;
  danmakuEnabled?: boolean;
  danmakuAreaRatio?: number;
  onOpenDanmakuSettings?: () => void;
  onRefreshDanmakuState?: () => void;
  onQueueSelect: (index: number) => void;
  onBrowseOpen: (media: ImportedMedia, queue?: ImportedMedia[], queueIndex?: number, queueKind?: 'folder-directory' | 'collection') => void;
  onAutoMiniWindowChange: (enabled: boolean) => void;
  onPlaybackEvent: (event: PlaybackEvent) => void;
};

export function PlayerPage({
  portraitChrome,
  onClose,
  dark,
  foreground,
  secondary,
  accent,
  screenWidth,
  request,
  folderRoots,
  folderEntries,
  mediaCatalog,
  metadataRecords,
  history,
  playerVisible,
  touchGestures,
  miniTransportRequest,
  reduceTransparency,
  opaqueColor,
  danmakuEnabled,
  danmakuAreaRatio,
  onOpenDanmakuSettings,
  onRefreshDanmakuState,
  onQueueSelect,
  onBrowseOpen,
  onAutoMiniWindowChange,
  onPlaybackEvent,
}: PlayerPageProps) {
  const sharedPreferences = useSyncExternalStore(
    subscribePlayerPreferences,
    getPlayerPreferencesSnapshot,
    getPlayerPreferencesSnapshot,
  );
  const castState = useDLNACastState();
  const [activeSessionId, setActiveSessionId] = useState<string | null>(request?.sessionId ?? null);
  const activeSessionIdRef = useRef<string | null>(request?.sessionId ?? null);
  activeSessionIdRef.current = request?.sessionId ?? activeSessionId;
  const returnToAdvancedRef = useRef(false);
  const [nativeGeneration, setNativeGeneration] = useState<string | null>(null);
  const [currentRate, setCurrentRate] = useState<PlaybackRate>(sharedPreferences.rate);
  const [currentFit, setCurrentFit] = useState<VideoFit>(sharedPreferences.fit);
  const [stageWidth, setStageWidth] = useState(screenWidth);
  const [portraitPlaying, setPortraitPlaying] = useState<boolean | null>(null);
  const [portraitDuration, setPortraitDuration] = useState(0);
  const [fullscreen, setFullscreen] = useState(false);
  const [queueSheetVisible, setQueueSheetVisible] = useState(false);
  const [advancedControlsVisible, setAdvancedControlsVisible] = useState(false);
  const [subtitleSettingsVisible, setSubtitleSettingsVisible] = useState(false);
  const pendingSheetSession = useRef<string | null>(null);
  const presentationContext = useRef({session: request?.sessionId ?? activeSessionId, visible: playerVisible});
  presentationContext.current = {session: request?.sessionId ?? activeSessionId, visible: playerVisible};
  const [pendingPortraitSheet, setPendingPortraitSheet] = useState<'subtitles' | 'queue' | 'advanced' | null>(null);
  const [subtitleDelaySeconds, setSubtitleDelaySeconds] = useState(0);
  const [subtitleDelayDraftSeconds, setSubtitleDelayDraftSeconds] = useState(0);
  const [subtitlePreferenceReady, setSubtitlePreferenceReady] = useState(false);
  const [tracks, setTracks] = useState<PlayerTracksSnapshot | null>(null);
  const [controlCommand, setControlCommand] = useState('');
  const [controlStatus, setControlStatus] = useState('');
  const [statsHudEnabled, setStatsHudEnabled] = useState(false);
  const [videoAdjustPreset, setVideoAdjustPreset] = useState('standard');
  const aiSubtitles = useAISubtitleSettings();
  const subtitleScanSequence = useRef(0);
  const subtitleScanContext = useRef({sessionId: request?.sessionId, generation: nativeGeneration, visible: playerVisible});
  subtitleScanContext.current = {sessionId: request?.sessionId, generation: nativeGeneration, visible: playerVisible};
  const [subtitleScanResult, setSubtitleScanResult] = useState<{sessionId: string; generation: string; value: string} | null>(null);
  const subtitleDirectoryContext = useRef({
    sessionId: request?.sessionId,
    generation: nativeGeneration,
    visible: playerVisible,
    media: request?.media,
    root: folderRoots.find(root => root.id === request?.media.folderRootId),
    records: metadataRecords,
  });
  subtitleDirectoryContext.current = {
    sessionId: request?.sessionId,
    generation: nativeGeneration,
    visible: playerVisible,
    media: request?.media,
    root: folderRoots.find(root => root.id === request?.media.folderRootId),
    records: metadataRecords,
  };
  const subtitleDirectoryController = useRef<SubtitleDirectoryController | null>(null);
  if (!subtitleDirectoryController.current) {
    subtitleDirectoryController.current = new SubtitleDirectoryController(() => subtitleDirectoryContext.current);
  }
  const directoryContextKey = subtitleDirectoryContextKey(subtitleDirectoryContext.current);
  const previousDirectoryContextKey = useRef(directoryContextKey);
  const [subtitleInvalidationPending, setSubtitleInvalidationPending] = useState(false);

  useEffect(() => onSubtitleDirectoryAuthorizationRevoked(rootId => {
    if (rootId && rootId !== subtitleDirectoryContext.current.root?.id) return;
    const hadContext = subtitleDirectoryController.current?.invalidate();
    subtitleScanSequence.current += 1;
    setSubtitleScanResult(null);
    if (hadContext) setSubtitleInvalidationPending(true);
  }), []);

  useEffect(() => {
    if (previousDirectoryContextKey.current === directoryContextKey) return;
    previousDirectoryContextKey.current = directoryContextKey;
    const hadContext = subtitleDirectoryController.current?.invalidate();
    subtitleScanSequence.current += 1;
    setSubtitleScanResult(null);
    if (hadContext) setSubtitleInvalidationPending(true);
  }, [directoryContextKey]);

  useEffect(() => () => {
    subtitleScanSequence.current += 1;
    subtitleDirectoryController.current?.invalidate();
  }, []);

  const [outputVolume, setOutputVolume] = useState<number | null>(null);
  const [outputVolumeType, setOutputVolumeType] = useState<'systemVolume' | 'playerVolume' | null>(null);
  const [displayBrightness, setDisplayBrightness] = useState<number | null>(null);
  const outputVolumeConfirmedRef = useRef<number | null>(null);
  const brightnessConfirmedRef = useRef<number | null>(null);
  const commandSequence = useRef(0);
  const [pendingCommandType, setPendingCommandType] = useState<string | null>(null);
  const pendingCommand = useRef<{
    id: string;
    type: string;
    sessionId: string;
    generation: string;
    value: number | string | boolean;
    source?: 'manual' | 'restore' | 'preview';
  } | null>(null);
  const pendingCommandTimer = useRef<ReturnType<typeof setTimeout> | null>(null);
  const pendingCommandTimeoutRef = useRef<(timedOutId: string) => void>(() => {});
  const setPendingCommand = useCallback((next: typeof pendingCommand.current) => {
    if (pendingCommandTimer.current) {
      clearTimeout(pendingCommandTimer.current);
      pendingCommandTimer.current = null;
    }
    pendingCommand.current = next;
    setPendingCommandType(next?.type ?? null);
    if (next && next.type !== 'externalSubtitlePick') {
      const id = next.id;
      pendingCommandTimer.current = setTimeout(() => {
        pendingCommandTimer.current = null;
        pendingCommandTimeoutRef.current(id);
      }, 6000);
    }
  }, []);

  useEffect(() => () => {
    if (pendingCommandTimer.current) {
      clearTimeout(pendingCommandTimer.current);
      pendingCommandTimer.current = null;
    }
  }, []);

  const sessionGeneration = useRef<string | null>(null);
  const highestGeneration = useRef<number | null>(null);
  const preferenceQueue = useRef<Promise<void>>(Promise.resolve());
  const subtitlePreferenceQueue = useRef<Promise<void>>(Promise.resolve());
  const savedSubtitleDelayRef = useRef(0);
  const subtitlePreferenceReadyRef = useRef(false);
  const subtitleRestoreGenerationsRef = useRef(new Set<string>());
  const displayLevelPreviewQueue = useRef(new Map<string, {
    value: number;
    sessionId: string;
    generation: string;
  }>());

  // This fallback is presentation-only until the user explicitly chooses a card.
  // Do not change portrait navigation or auto-next by manufacturing a playback request.
  const landscapeEpisodeQueue = useMemo(() => {
    if (!request) return undefined;
    if (request.queue && request.queueIndex !== undefined) {
      return {items: request.queue, index: request.queueIndex, explicit: true};
    }
    const matches = buildAnimeLibraryWorks(mediaCatalog, metadataRecords, {groupLocalEpisodes: true})
      .filter(work => work.files.some(item => item.id === request.media.id));
    if (matches.length === 1 && matches[0].files.length >= 2) {
      const items = matches[0].files;
      return {items, index: items.findIndex(item => item.id === request.media.id), explicit: false};
    }
    return {items: [request.media], index: 0, explicit: false};
  }, [request, mediaCatalog, metadataRecords]);

  const episodeQueueJson = useMemo(() => {
    if (!request || !landscapeEpisodeQueue || landscapeEpisodeQueue.items.length < 1) return '';
    return JSON.stringify({
      sessionId: request.sessionId,
      currentIndex: landscapeEpisodeQueue.index,
      items: landscapeEpisodeQueue.items.map((item, index) => {
        const parsed = parseAnimeFilename(item.name);
        const subject = getConfirmedAnimeSubject(item, metadataRecords);
        return {
          index,
          mediaId: item.id,
          relativePath: item.relativePath,
          ...(item.fileGrant ? {fileGrant: item.fileGrant} : {}),
          ...(item.fileIdentity ? {fileIdentity: item.fileIdentity} : {}),
          ...(item.folderGrant && item.folderPath ? {folderGrant: item.folderGrant, folderPath: item.folderPath} : {}),
          title: parsed.episode === undefined ? item.name : subject?.nameCn || subject?.name || parsed.title || item.name,
          episodeLabel: [
            parsed.season !== undefined ? `第 ${parsed.season} 季` : '',
            parsed.episode !== undefined ? `第 ${parsed.episode} 集` : '',
          ].filter(Boolean).join(' · '),
        };
      }),
    });
  }, [request, landscapeEpisodeQueue, metadataRecords]);

  useEffect(() => {
    let active = true;
    loadSubtitleDelayPreference()
      .then(saved => {
        if (!active) return;
        savedSubtitleDelayRef.current = saved.delaySeconds;
        subtitlePreferenceReadyRef.current = true;
        setSubtitlePreferenceReady(true);
      })
      .catch(() => {
        if (!active) return;
        savedSubtitleDelayRef.current = 0;
        subtitlePreferenceReadyRef.current = true;
        setSubtitlePreferenceReady(true);
        setControlStatus('字幕同步偏好读取失败；使用 0 秒。');
      });
    return () => { active = false; };
  }, []);

  useEffect(() => {
    if (pendingCommand.current?.type !== 'rate') setCurrentRate(sharedPreferences.rate);
    if (pendingCommand.current?.type !== 'fit') setCurrentFit(sharedPreferences.fit);
  }, [sharedPreferences.rate, sharedPreferences.fit]);

  useEffect(() => {
    setActiveSessionId(request?.sessionId ?? null);
    setPortraitPlaying(null);
    setPortraitDuration(0);
    setNativeGeneration(null);
    setTracks(null);
    setFullscreen(false);
    setQueueSheetVisible(false);
    setPendingPortraitSheet(null);
    pendingSheetSession.current = null;
    setAdvancedControlsVisible(false);
    setSubtitleSettingsVisible(false);
    setSubtitleDelaySeconds(0);
    setSubtitleDelayDraftSeconds(0);
    setOutputVolume(null);
    setOutputVolumeType(null);
    setDisplayBrightness(null);
    outputVolumeConfirmedRef.current = null;
    brightnessConfirmedRef.current = null;
    displayLevelPreviewQueue.current.clear();
    setControlStatus('');
    setPendingCommand(null);
    sessionGeneration.current = null;
    highestGeneration.current = null;
    subtitleRestoreGenerationsRef.current.clear();
  }, [request?.sessionId, setPendingCommand]);

  const sendCommand = useCallback((type: string, value: number | string | boolean, source?: 'manual' | 'restore' | 'preview'): boolean => {
    if (!activeSessionId) return false;
    const generation = sessionGeneration.current;
    if (!generation) {
      setControlStatus('等待 VLC 会话就绪…');
      return false;
    }
    if (pendingCommand.current?.type === 'externalSubtitlePick' && (type === 'subtitleTrack' || type === 'externalSubtitlePick')) setPendingCommand(null);
    if (pendingCommand.current) {
      setControlStatus('正在应用上一项设置…');
      return false;
    }
    commandSequence.current += 1;
    const id = String(commandSequence.current);
    setPendingCommand({id, type, sessionId: activeSessionId, generation, value, source});
    setControlStatus('正在应用…');
    setControlCommand(JSON.stringify({
      sessionId: activeSessionId,
      generation,
      requestId: id,
      type,
      value,
    }));
    return true;
  }, [activeSessionId, setPendingCommand]);

  useEffect(() => {
    if (subtitleInvalidationPending && !pendingCommand.current && sendCommand('subtitleDirectoryInvalidate', '')) setSubtitleInvalidationPending(false);
  }, [subtitleInvalidationPending, controlStatus, nativeGeneration, sendCommand]);

  useEffect(() => {
    if (!subtitleScanResult || subtitleInvalidationPending) return;
    if (subtitleScanResult.sessionId !== activeSessionId || subtitleScanResult.generation !== nativeGeneration || !playerVisible) {
      setSubtitleScanResult(null); return;
    }
    if (!pendingCommand.current && sendCommand('subtitleDirectoryResult', subtitleScanResult.value)) setSubtitleScanResult(null);
  }, [subtitleScanResult, subtitleInvalidationPending, activeSessionId, nativeGeneration, playerVisible, controlStatus, sendCommand]);

  async function scanSubtitleDirectory(raw: string, generation: string) {
    const sessionId = request?.sessionId;
    if (!sessionId) return;
    let payload: {token?: string; smartEnabled?: boolean; explicitIntent?: string};
    try {payload = JSON.parse(raw);} catch {payload = {token: raw, smartEnabled: true};}
    if (!payload || typeof payload.token !== 'string' || !payload.token || payload.token.length > 128) return;
    const options: SubtitleScanOptions = {
      smartEnabled: payload.smartEnabled === true,
      explicitIntent: payload.explicitIntent === 'manual' || payload.explicitIntent === 'off' ? payload.explicitIntent : 'none',
    };
    const attempt = ++subtitleScanSequence.current;
    const contextKey = subtitleDirectoryContextKey(subtitleDirectoryContext.current);
    const result = await subtitleDirectoryController.current!.scan(payload.token, options);
    const current = subtitleScanContext.current;
    if (!result || attempt !== subtitleScanSequence.current || current.sessionId !== sessionId || current.generation !== generation || !current.visible ||
        subtitleDirectoryContextKey(subtitleDirectoryContext.current) !== contextKey) return;
    setSubtitleScanResult({sessionId, generation, value: JSON.stringify(result)});
  }

  function flushDisplayLevelPreview() {
    if (pendingCommand.current || !activeSessionId || !sessionGeneration.current) return;
    const first = displayLevelPreviewQueue.current.entries().next();
    if (first.done) return;
    const [type, preview] = first.value;
    displayLevelPreviewQueue.current.delete(type);
    if (preview.sessionId !== activeSessionId || preview.generation !== sessionGeneration.current) {
      flushDisplayLevelPreview();
      return;
    }
    if (!sendCommand(type, preview.value, 'preview')) {
      displayLevelPreviewQueue.current.set(type, preview);
    }
  }
  pendingCommandTimeoutRef.current = (timedOutId: string) => {
    const timedOut = pendingCommand.current;
    if (!timedOut || timedOut.id !== timedOutId) return;
    setPendingCommand(null);
    if (timedOut.type === 'subtitleDelay') {
      setSubtitleDelayDraftSeconds(subtitleDelaySeconds);
    }
    if (timedOut.source !== 'preview') {
      setControlStatus('设置确认超时，请重试');
    }
    flushDisplayLevelPreview();
  };

  function queueDisplayLevelPreview(type: 'systemVolume' | 'playerVolume' | 'brightness', value: number) {
    const generation = sessionGeneration.current;
    if (!activeSessionId || !generation || !Number.isFinite(value)) return;
    const pending = pendingCommand.current;
    if (pending?.source === 'preview' && pending.type === type && Number(pending.value) === value) return;
    const queued = displayLevelPreviewQueue.current.get(type);
    if (queued?.sessionId === activeSessionId && queued.generation === generation && queued.value === value) return;
    const confirmed = type === 'brightness'
      ? brightnessConfirmedRef.current
      : outputVolumeConfirmedRef.current;
    if (!queued && !(pending?.source === 'preview' && pending.type === type) &&
        confirmed !== null && Math.abs(confirmed - value) < 0.5) return;
    displayLevelPreviewQueue.current.set(type, {value, sessionId: activeSessionId, generation});
    flushDisplayLevelPreview();
  }

  function pendingDisplayLevelDraft(type: string): number | null {
    const queued = displayLevelPreviewQueue.current.get(type);
    if (queued && queued.sessionId === activeSessionId && queued.generation === sessionGeneration.current) {
      return queued.value;
    }
    const pending = pendingCommand.current;
    if (pending?.source === 'preview' && pending.type === type &&
        pending.sessionId === activeSessionId && pending.generation === sessionGeneration.current) {
      const value = Number(pending.value);
      return Number.isFinite(value) ? value : null;
    }
    return null;
  }

  function queuedDisplayLevelDraft(type: string): number | null {
    const queued = displayLevelPreviewQueue.current.get(type);
    return queued && queued.sessionId === activeSessionId && queued.generation === sessionGeneration.current
      ? queued.value
      : null;
  }

  const previousPlayerVisible = useRef(playerVisible);
  const pauseOnMinimizePending = useRef(false);
  const lastMiniTransportRequest = useRef<{id: number; sessionId: string} | null>(null);
  const remoteSubtitlesSentForRef = useRef<string | null>(null);

  useEffect(() => {
    if (playerVisible) {
      previousPlayerVisible.current = true;
      pauseOnMinimizePending.current = false;
      return;
    }
    if (previousPlayerVisible.current) {
      setQueueSheetVisible(false);
      setPendingPortraitSheet(null);
      pendingSheetSession.current = null;
      setAdvancedControlsVisible(false);
      setSubtitleSettingsVisible(false);
      previousPlayerVisible.current = false;
      pauseOnMinimizePending.current = true;
    }
    if (pauseOnMinimizePending.current && nativeGeneration && sendCommand('playPause', false)) {
      pauseOnMinimizePending.current = false;
    }
  }, [controlStatus, nativeGeneration, playerVisible, sendCommand]);

  useEffect(() => {
    if (!miniTransportRequest || miniTransportRequest.sessionId !== activeSessionId ||
        (lastMiniTransportRequest.current?.sessionId === miniTransportRequest.sessionId &&
          lastMiniTransportRequest.current.id === miniTransportRequest.id)) return;
    if (sendCommand('playPause', miniTransportRequest.playing)) {
      lastMiniTransportRequest.current = {
        id: miniTransportRequest.id,
        sessionId: miniTransportRequest.sessionId,
      };
    }
  }, [activeSessionId, controlStatus, miniTransportRequest, nativeGeneration, sendCommand]);

  useEffect(() => {
    const subs = request?.media.remoteSubtitles;
    if (!activeSessionId || !nativeGeneration || !subs || subs.length === 0) return;
    const token = `${activeSessionId}:${nativeGeneration}`;
    if (remoteSubtitlesSentForRef.current === token) return;
    if (sendCommand('addRemoteSubtitles', JSON.stringify(subs))) {
      remoteSubtitlesSentForRef.current = token;
    }
  }, [activeSessionId, nativeGeneration, request?.media.remoteSubtitles, sendCommand]);

  const restoreSubtitleDelayForCurrentGeneration = useCallback(() => {
    if (!subtitlePreferenceReadyRef.current || !tracks?.subtitleReady ||
        !activeSessionId || !sessionGeneration.current) return;
    const generation = sessionGeneration.current;
    const key = `${activeSessionId}:${generation}`;
    if (subtitleRestoreGenerationsRef.current.has(key)) return;
    if (sendCommand('subtitleDelay', savedSubtitleDelayRef.current, 'restore')) {
      subtitleRestoreGenerationsRef.current.add(key);
    }
  }, [activeSessionId, sendCommand, tracks?.subtitleReady]);

  function submitSubtitleDelay(value: number) {
    const normalized = normalizeSubtitleDelaySeconds(value);
    setSubtitleDelayDraftSeconds(normalized);
    if (normalized === subtitleDelaySeconds && normalized === savedSubtitleDelayRef.current) return;
    if (!subtitlePreferenceReady || !tracks?.subtitleReady || !nativeGeneration) {
      setControlStatus('等待当前 VLC 字幕状态就绪…');
      setSubtitleDelayDraftSeconds(subtitleDelaySeconds);
      return;
    }
    if (!sendCommand('subtitleDelay', normalized, 'manual')) {
      setSubtitleDelayDraftSeconds(subtitleDelaySeconds);
    }
  }

  useEffect(() => {
    restoreSubtitleDelayForCurrentGeneration();
  }, [activeSessionId, controlStatus, nativeGeneration, restoreSubtitleDelayForCurrentGeneration, subtitlePreferenceReady, tracks?.subtitleReady]);

  function persistApplied(patch: Partial<PlayerPreferences>) {
    preferenceQueue.current = preferenceQueue.current
      .catch(() => undefined)
      .then(() => updatePlayerPreferences(patch))
      .then(() => setControlStatus('已应用并保存'))
      .catch(() => setControlStatus('已应用，但偏好保存失败'));
  }

  function openChildSheet(target: 'subtitles' | 'queue') {
    if (portraitChrome && advancedControlsVisible) {
      returnToAdvancedRef.current = true;
      pendingSheetSession.current = request?.sessionId ?? activeSessionId;
      setPendingPortraitSheet(target); setAdvancedControlsVisible(false);
    } else {
      returnToAdvancedRef.current = false;
      if (target === 'subtitles') setSubtitleSettingsVisible(true);
      else setQueueSheetVisible(true);
    }
  }
  function finishAdvancedDismiss() {
    if (!presentationContext.current.visible || presentationContext.current.session !== (request?.sessionId ?? activeSessionId) || pendingSheetSession.current !== presentationContext.current.session) {setPendingPortraitSheet(null); return;}
    if (pendingPortraitSheet === 'subtitles') setSubtitleSettingsVisible(true);
    if (pendingPortraitSheet === 'queue') setQueueSheetVisible(true);
    setPendingPortraitSheet(null);
  }
  function closeChildSheet(target: 'subtitles' | 'queue') {
    if (portraitChrome && returnToAdvancedRef.current) {
      pendingSheetSession.current = request?.sessionId ?? activeSessionId;
      setPendingPortraitSheet('advanced');
    }
    returnToAdvancedRef.current = false;
    if (target === 'subtitles') setSubtitleSettingsVisible(false);
    else setQueueSheetVisible(false);
  }
  function finishChildDismiss() {
    if (!presentationContext.current.visible || presentationContext.current.session !== (request?.sessionId ?? activeSessionId) || pendingSheetSession.current !== presentationContext.current.session) {setPendingPortraitSheet(null); return;}
    if (pendingPortraitSheet === 'advanced') {setPendingPortraitSheet(null); setAdvancedControlsVisible(true);}
  }

  function handlePlayerEvent(event: PlaybackEvent) {
    if (event.type === 'fileReferenceRequested') {
      const expected = request?.sessionId ?? activeSessionId;
      if (playerVisible && !fullscreen && (!expected || event.sessionId === expected) &&
          (!sessionGeneration.current || event.generation === sessionGeneration.current)) onPlaybackEvent(event);
      return;
    }
    if (event.type === 'portraitActionRequested') {
      if (!portraitChrome || !playerVisible || fullscreen || event.controlType !== 'portraitNavigation') return;
      const expectedSession = request?.sessionId ?? activeSessionId;
      const current = expectedSession && event.sessionId === expectedSession && event.generation === sessionGeneration.current;
      const canClose = !expectedSession || (event.sessionId === expectedSession && (!sessionGeneration.current || event.generation === sessionGeneration.current));
      if (event.controlValue === 'close' && canClose) {
        if (current && event.mediaId && (!request || event.mediaId === request.media.id)) onPlaybackEvent(event);
        onClose();
      } else if (event.controlValue === 'settings' && current) setAdvancedControlsVisible(true);
      return;
    }
    const validSession = event.sessionId === activeSessionId ||
      event.sessionId === request?.sessionId || event.type === 'imported' ||
      (event.type === 'opened' && request == null &&
        (!activeSessionId || event.sessionId === activeSessionId)) ||
      (event.type === 'displayLevelChanged' && request == null &&
        (!activeSessionId || event.sessionId === activeSessionId));
    if (!validSession) return;
    if (event.generation) {
      const incomingGeneration = Number(event.generation);
      if (!Number.isFinite(incomingGeneration)) return;
      if (highestGeneration.current !== null &&
          incomingGeneration < highestGeneration.current) return;
      if (highestGeneration.current === null ||
          incomingGeneration > highestGeneration.current) {
        const recycledGeneration = highestGeneration.current !== null;
        highestGeneration.current = incomingGeneration;
        sessionGeneration.current = event.generation;
        setNativeGeneration(event.generation);
        if (recycledGeneration) {
          setPendingCommand(null);
          displayLevelPreviewQueue.current.clear();
          setTracks(null);
          setSubtitleDelaySeconds(0);
          setSubtitleDelayDraftSeconds(0);
        }
      } else if (sessionGeneration.current !== null &&
          sessionGeneration.current !== event.generation) {
        return;
      }
    }
    if (typeof event.isPlaying === 'boolean') setPortraitPlaying(event.isPlaying);
    if (typeof event.durationMs === 'number' && Number.isFinite(event.durationMs) && event.durationMs > 0) setPortraitDuration(event.durationMs);
    if (event.type === 'controlRequested') {
      const type = event.controlType;
      const raw = event.controlValue ?? '';
      if (type === 'playbackEndMode' && (raw === 'pause' || raw === 'next' || raw === 'listLoop' || raw === 'singleLoop')) {
        const mode = raw as PlaybackEndMode;
        updatePlayerPreferences({endMode: mode, autoNext: mode === 'next' || mode === 'listLoop'}).catch(() => undefined);
        return;
      }
      if (type === 'autoMiniWindow') {
        onAutoMiniWindowChange(raw === 'true');
        return;
      }
      if (event.sessionId !== activeSessionId || event.generation !== sessionGeneration.current) return;
      if (type === 'replay') {onPlaybackEvent(event);}
      else if (type === 'subtitleDirectoryScan' && event.generation) {scanSubtitleDirectory(raw, event.generation).catch(() => {});}
      else if (type === 'subtitleDirectoryInvalidate') {subtitleDirectoryController.current?.invalidate(); subtitleScanSequence.current += 1; setSubtitleScanResult(null);}
      else if (type === 'fit' && (raw === 'full' || raw === 'stretch' || raw === 'fill')) sendCommand(type, raw);
      else if (type === 'externalSubtitlePick') sendCommand(type, '');
      else if (type === 'subtitleDelay' && Number.isFinite(Number(raw))) submitSubtitleDelay(Number(raw));
      else if (type && ['rate', 'audioTrack', 'subtitleTrack', 'audioAuto', 'subtitleAuto'].includes(type)) {
        const value = Number(raw);
        if (Number.isFinite(value)) sendCommand(type, value);
      }
      return;
    }
    if (event.type === 'subtitleSettingsRequested') {
      if (event.sessionId === activeSessionId && event.generation === sessionGeneration.current) openChildSheet('subtitles');
      return;
    }
    if (event.type === 'imported') {
      setActiveSessionId(event.sessionId);
      setTracks(null);
      setFullscreen(false);
    }
    if (event.type === 'displayLevelChanged') {
      const value = Number(event.controlValue);
      if (event.controlType === 'systemVolume' || event.controlType === 'playerVolume') {
        if (Number.isFinite(value)) {
          const confirmed = Math.max(0, Math.min(100, value));
          outputVolumeConfirmedRef.current = confirmed;
          setOutputVolume(pendingDisplayLevelDraft(event.controlType) ?? confirmed);
        }
        setOutputVolumeType(event.controlType);
      } else if (event.controlType === 'brightness') {
        const confirmed = Number.isFinite(value) ? Math.max(5, Math.min(100, value)) : null;
        brightnessConfirmedRef.current = confirmed;
        setDisplayBrightness(confirmed === null ? null : pendingDisplayLevelDraft('brightness') ?? confirmed);
      }
      return;
    }
    if (event.type === 'opened' && request == null) setActiveSessionId(event.sessionId);
    if (event.type === 'fullscreenChanged' && event.controlType === 'fullscreen') {
      setFullscreen(event.controlValue === 'true');
      onPlaybackEvent(event);
      return;
    }
    if (event.type === 'episodeSelected' && event.controlType === 'episodeSelection') {
      const index = Number(event.controlValue);
      if (landscapeEpisodeQueue && event.sessionId === activeSessionId &&
          event.generation === sessionGeneration.current && Number.isInteger(index) &&
          index >= 0 && index < landscapeEpisodeQueue.items.length && index !== landscapeEpisodeQueue.index) {
        if (landscapeEpisodeQueue.explicit) onQueueSelect(index);
        else onBrowseOpen(landscapeEpisodeQueue.items[index], landscapeEpisodeQueue.items, index, 'collection');
      }
      return;
    }
    if (event.type === 'tracks' && event.tracksJson) {
      try {
        const snapshot = JSON.parse(event.tracksJson) as PlayerTracksSnapshot;
        if (event.generation) setTracks(snapshot);
      } catch {
        setControlStatus('无法读取当前轨道列表');
      }
    }
    if ((event.type === 'controlApplied' || event.type === 'controlFailed') &&
        event.controlType === 'subtitleDelay') {
      const pending = pendingCommand.current;
      const matchesPending = pending?.type === 'subtitleDelay' &&
        event.controlRequestId === pending.id &&
        event.sessionId === pending.sessionId &&
        event.generation === pending.generation;
      if (matchesPending && pending) {
        if (event.type === 'controlFailed') {
          setPendingCommand(null);
          setSubtitleDelayDraftSeconds(subtitleDelaySeconds);
          setControlStatus(event.controlError || 'VLC 未能应用字幕同步');
        } else {
          const applied = Number(event.controlValue);
          const requested = normalizeSubtitleDelaySeconds(Number(pending.value));
          if (Number.isFinite(applied) && Math.abs(applied - requested) <= 0.01) {
            const confirmed = normalizeSubtitleDelaySeconds(applied);
            setPendingCommand(null);
            setSubtitleDelaySeconds(confirmed);
            setSubtitleDelayDraftSeconds(confirmed);
            if (pending.source === 'manual') {
              savedSubtitleDelayRef.current = confirmed;
              subtitlePreferenceQueue.current = subtitlePreferenceQueue.current
                .catch(() => undefined)
                .then(() => saveSubtitleDelayPreference(confirmed))
                .then(() => {
                  if (activeSessionIdRef.current === pending.sessionId &&
                      sessionGeneration.current === pending.generation &&
                      pendingCommand.current === null) {
                    setControlStatus('字幕同步已应用并保存');
                  }
                })
                .catch(() => setControlStatus('字幕同步已应用，但偏好保存失败'));
            } else {
              savedSubtitleDelayRef.current = confirmed;
              setControlStatus('字幕同步已恢复');
            }
          } else {
            setPendingCommand(null);
            setSubtitleDelayDraftSeconds(subtitleDelaySeconds);
            setControlStatus('VLC 回读的字幕延迟与请求不符；保留上次确认值');
          }
        }
      }
      flushDisplayLevelPreview();
      onPlaybackEvent(event);
      return;
    }
    if (event.type === 'controlApplied' || event.type === 'controlFailed') {
      if (event.generation && request?.sessionId && event.sessionId !== request.sessionId &&
          event.sessionId !== activeSessionId) return;
      if (event.controlRequestId &&
          pendingCommand.current?.id !== event.controlRequestId) return;
      if (event.controlType === 'systemVolume' || event.controlType === 'playerVolume') {
        const value = Number(event.controlValue);
        if (event.type === 'controlApplied' && Number.isFinite(value)) {
          const confirmed = Math.max(0, Math.min(100, value));
          outputVolumeConfirmedRef.current = confirmed;
          setOutputVolume(queuedDisplayLevelDraft(event.controlType) ?? confirmed);
          setOutputVolumeType(event.controlType);
        } else if (event.type === 'controlFailed') {
          setOutputVolume(queuedDisplayLevelDraft(event.controlType) ?? outputVolumeConfirmedRef.current);
          setControlStatus(event.controlError || '音量调节不可用，请使用系统控制');
        }
        if (pendingCommand.current?.id === event.controlRequestId) {
          setPendingCommand(null);
          if (event.type === 'controlApplied') setControlStatus('');
        }
        flushDisplayLevelPreview();
        onPlaybackEvent(event);
        return;
      }
      if (event.controlType === 'brightness') {
        const value = Number(event.controlValue);
        if (event.type === 'controlApplied' && Number.isFinite(value)) {
          const confirmed = Math.max(5, Math.min(100, value));
          brightnessConfirmedRef.current = confirmed;
          setDisplayBrightness(queuedDisplayLevelDraft('brightness') ?? confirmed);
        } else if (event.type === 'controlFailed') {
          setDisplayBrightness(queuedDisplayLevelDraft('brightness') ?? brightnessConfirmedRef.current);
          setControlStatus(event.controlError || '亮度调节不可用，请使用系统控制');
        }
        if (pendingCommand.current?.id === event.controlRequestId) {
          setPendingCommand(null);
          if (event.type === 'controlApplied') setControlStatus('');
        }
        flushDisplayLevelPreview();
        onPlaybackEvent(event);
        return;
      }
      if (event.type === 'controlFailed') {
        setControlStatus(event.controlError || 'VLC 未应用此设置');
      } else if (event.controlType === 'rate' && event.controlValue) {
        const applied = Number(event.controlValue) as PlaybackRate;
        if ((PLAYBACK_RATES as readonly number[]).includes(applied)) {
          setCurrentRate(applied);
          if (pendingCommand.current?.type === 'rate' &&
              pendingCommand.current.id === event.controlRequestId) {
            persistApplied({rate: applied});
          } else {
            setControlStatus('VLC 已应用保存的速度');
          }
        }
      } else if (event.controlType === 'fit' && (
                   event.controlValue === 'full' ||
                   event.controlValue === 'stretch' ||
                   event.controlValue === 'fill')) {
        const applied = event.controlValue as VideoFit;
        setCurrentFit(applied);
        if (pendingCommand.current?.type === 'fit' &&
            pendingCommand.current.id === event.controlRequestId) {
          persistApplied({fit: applied});
        } else {
          setControlStatus('VLC 已应用保存的画面适配');
        }
      } else if (event.controlType === 'externalSubtitlePick') {
        setControlStatus(event.controlValue
          ? `已加载外置字幕：${event.controlValue}`
          : '已加载外置字幕');
      } else if (event.controlType === 'aiGenerate') {
        setControlStatus('正在后台生成 AI 字幕…');
      } else if (event.controlType === 'aiCancel') {
        setControlStatus('已请求取消 AI 字幕生成');
      } else if (event.controlType === 'danmakuEnabled') {
        setControlStatus(event.controlValue === 'false' ? '已关闭弹幕' : '已开启弹幕');
        onRefreshDanmakuState?.();
      } else if (event.controlType === 'danmakuArea') {
        setControlStatus('已更新弹幕显示区域');
        onRefreshDanmakuState?.();
      } else if (event.controlType === 'danmakuOffsetDelta') {
        setControlStatus(`弹幕时间偏移：${event.controlValue || '0.0'}s`);
      } else if (event.controlType === 'danmakuPickLocal') {
        setControlStatus('请选择本地 XML 或 JSON 弹幕文件');
      } else if (event.controlType === 'castOpenPicker') {
        setControlStatus('正在打开 DLNA 设备选择列表');
      } else if (event.controlType === 'castDisconnect') {
        setControlStatus('已结束投屏并恢复本地播放');
      } else if (event.controlType === 'statsHud') {
        const nextHud = event.controlValue === 'true';
        setStatsHudEnabled(nextHud);
        setControlStatus(nextHud ? '已开启播放信息 HUD' : '已关闭播放信息 HUD');
      } else if (event.controlType === 'videoAdjustPreset') {
        const nextPreset = event.controlValue || 'standard';
        setVideoAdjustPreset(nextPreset);
        setControlStatus('已应用画面色彩预设');
      } else if (event.controlType === 'videoAdjustReset') {
        setVideoAdjustPreset('standard');
        setControlStatus('已还原标准画面色彩');
      } else if (event.controlType === 'openVideoAdjust') {
        setControlStatus('已打开画面色彩与原画对比面板');
      } else {
        setControlStatus('VLC 已应用');
      }
      if (pendingCommand.current?.id === event.controlRequestId) {
        setPendingCommand(null);
      }
      flushDisplayLevelPreview();
    }
    onPlaybackEvent(event);
  }

  const playerDetailWide = !portraitChrome && screenWidth >= 1000;
  const displayCurrent = request ? mediaCatalog.find(item => item.id === request.media.id) ?? request.media : null;
  const portraitCurrent = portraitChrome ? displayCurrent : null;
  const currentEntryInfo = portraitCurrent ? folderEntries.find(entry => (entry.mediaId ?? entry.id) === portraitCurrent.id && entry.rootId === portraitCurrent.folderRootId) : undefined;
  return (
    <View testID="player-detail-layout" style={[styles.pageBody, playerDetailWide && styles.playerPageWide, portraitChrome && styles.portraitPlayerBody]}>
      <View style={[styles.playerMainColumn, playerDetailWide && styles.playerMainColumnWide, portraitChrome && styles.portraitPlayerMain]}>
        <View testID="player-video-stage" nativeID="orvex-player-projection-stage" collapsable={false} onLayout={event => {const measured = event.nativeEvent.layout.width; if (measured > 0) setStageWidth(measured);}} style={styles.playerVideoStage}>
          <OrvexVLCPlayer
            style={[styles.player, {height: portraitChrome ? stageWidth * 9 / 16 : Math.max(220, (playerDetailWide ? screenWidth - 440 : screenWidth - 40) * 9 / 16)}]}
            portraitChrome={portraitChrome}
            portraitSettingsOpen={portraitChrome && (advancedControlsVisible || subtitleSettingsVisible || queueSheetVisible || pendingPortraitSheet !== null)}
            displayTitle={displayCurrent ? playerBrowserMediaTitle(displayCurrent, metadataRecords) : ''}
            sourcePath={request?.media.relativePath}
            sourceMediaId={request?.media.id}
            sourceFileGrant={request?.media.fileGrant}
            sourceFileIdentity={request?.media.fileIdentity}
            sourceHttpAuthKey={request?.media.remoteHttpAuthKey}
            sourceHttpAuthUser={request?.media.remoteHttpAuthUser}
            sourceHttpUserAgent={request?.media.remoteHttpUserAgent}
            sourceFolderGrant={request?.media.folderGrant}
            sourceFolderPath={request?.media.folderPath}
            sourceFolderRootId={request?.media.folderRootId}
            sourceFolderEntryId={request?.media.folderEntryId}
            accessibilityLabel={fullscreen ? '全屏播放' : '播放器播放'}
            startPositionMs={request?.positionMs ?? 0}
            sessionId={request?.sessionId}
            preferredRate={sharedPreferences.rate}
            preferredFit={sharedPreferences.fit}
            controlCommand={controlCommand}
            touchGestures={touchGestures}
            playerVisible={playerVisible}
            episodeQueueJson={episodeQueueJson}
            episodeAccentColor={accent}
            reduceTransparency={reduceTransparency}
            opaqueColor={opaqueColor}
            onPlaybackEvent={handlePlayerEvent}
          />
        </View>
        {portraitCurrent ? (
          <View testID="portrait-current-media" style={[styles.portraitPlayerInset, styles.portraitCurrentMedia]}>
            <Text numberOfLines={2} accessibilityRole="header" style={[styles.cardTitleSmall, {color: foreground}]}>{playerBrowserMediaTitle(portraitCurrent, metadataRecords)}</Text>
            <Text testID="portrait-playback-state" style={[styles.bodyText, {color: secondary}]}>
              {portraitPlaying === null ? '准备播放' : portraitPlaying ? '正在播放' : '已暂停'}
              {portraitDuration > 0 ? ` · ${formatTime(portraitDuration)}` : ''}
              {currentEntryInfo && Number.isFinite(currentEntryInfo.size) && currentEntryInfo.size > 0 ? ` · ${formatBytes(currentEntryInfo.size)}` : ''}
            </Text>
          </View>
        ) : null}
        {activeSessionId ? (
          <View>
            {!portraitChrome ? (
              <Pressable
                testID="player-advanced-toggle"
                accessibilityRole="button"
                accessibilityLabel="更多播放设置"
                accessibilityState={{expanded: advancedControlsVisible}}
                onPress={() => setAdvancedControlsVisible(value => !value)}
                style={styles.playerAdvancedToggle}
              >
                <OrvexSymbol symbolName="gearshape" pointSize={18} weight={5} tintHex={secondary} style={styles.playerAdvancedIcon} />
                <Text style={[styles.settingLabel, {color: secondary}]}>更多播放设置</Text>
                <Text style={{color: secondary}}>{advancedControlsVisible ? '⌃' : '⌄'}</Text>
              </Pressable>
            ) : null}
            <PlayerAdvancedContainer
              portrait={portraitChrome}
              visible={advancedControlsVisible}
              dark={dark}
              foreground={foreground}
              accent={accent}
              onClose={() => setAdvancedControlsVisible(false)}
              onDismiss={finishAdvancedDismiss}
            >
              <PlayerAdvancedSheet
                request={request}
                dark={dark}
                foreground={foreground}
                secondary={secondary}
                accent={accent}
                nativeGeneration={nativeGeneration}
                currentRate={currentRate}
                currentFit={currentFit}
                outputVolume={outputVolume}
                outputVolumeType={outputVolumeType}
                displayBrightness={displayBrightness}
                tracks={tracks}
                controlStatus={controlStatus}
                danmakuEnabled={danmakuEnabled}
                danmakuAreaRatio={danmakuAreaRatio}
                castActive={castState.active}
                castDeviceName={castState.deviceName}
                statsHudEnabled={statsHudEnabled}
                videoAdjustPreset={videoAdjustPreset}
                onQueueSelect={onQueueSelect}
                onOpenChildSheet={openChildSheet}
                onOpenDanmakuSettings={onOpenDanmakuSettings}
                onSendCommand={(type, value) => {
                  const ok = sendCommand(type, value);
                  if (ok && type === 'openVideoAdjust' && portraitChrome) {
                    setAdvancedControlsVisible(false);
                  }
                  return ok;
                }}
                onOutputVolumeChange={setOutputVolume}
                onDisplayBrightnessChange={setDisplayBrightness}
                onQueueDisplayLevelPreview={queueDisplayLevelPreview}
              />
            </PlayerAdvancedContainer>
          </View>
        ) : null}
      </View>
      {request ? (
        <PlayerFolderBrowser
          key={`${request.media.id}:${request.queueKind ?? ''}`}
          portraitChrome={portraitChrome}
          playing={portraitPlaying}
          projectionDuration={portraitDuration}
          request={request}
          roots={folderRoots}
          entries={folderEntries}
          mediaCatalog={mediaCatalog}
          metadataRecords={metadataRecords}
          history={history}
          screenWidth={screenWidth}
          dark={dark}
          foreground={foreground}
          secondary={secondary}
          accent={accent}
          onQueueSelect={onQueueSelect}
          onBrowseOpen={onBrowseOpen}
        />
      ) : null}
      <Modal
        animationType="slide"
        presentationStyle="pageSheet"
        testID="player-queue-modal"
        visible={queueSheetVisible}
        onRequestClose={() => closeChildSheet('queue')}
        onDismiss={finishChildDismiss}
      >
        <View style={[styles.playbackQueueSheet, dark ? styles.licenseModalDark : styles.licenseModalLight]}>
          <OrvexGlassSurface style={StyleSheet.absoluteFill} />
          <View style={styles.playbackQueueSheetHeader}>
            <Text style={[styles.cardTitle, {color: foreground}]}>选集</Text>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="关闭选集"
              onPress={() => closeChildSheet('queue')}
              style={styles.licenseHeaderAction}
            >
              <Text style={[styles.licenseHeaderActionText, {color: accent}]}>完成</Text>
            </Pressable>
          </View>
          {request?.queue && request.queueIndex !== undefined ? (
            <ScrollView contentContainerStyle={styles.playbackQueueList}>
              {request.queue.map((item, index) => {
                const episode = parseAnimeFilename(item.name).episode;
                const title = animeDisplayTitle(item.name);
                const selected = index === request.queueIndex;
                return (
                  <Pressable
                    key={item.id}
                    accessibilityRole="button"
                    accessibilityLabel={`第 ${episode ?? index + 1} 集，${title}`}
                    accessibilityHint={selected ? '当前正在播放' : '切换到此分集'}
                    accessibilityState={{selected}}
                    disabled={selected}
                    onPress={() => {
                      setQueueSheetVisible(false);
                      onQueueSelect(index);
                    }}
                    style={[styles.playbackQueueRow, selected && styles.playbackQueueRowSelected]}
                  >
                    <OrvexGlassSurface style={StyleSheet.absoluteFill} />
                    <Text style={[styles.playbackQueueRowTitle, {color: selected ? accent : foreground}]} numberOfLines={2}>
                      {`第 ${episode ?? index + 1} 集 · ${title}`}
                    </Text>
                    {selected ? <Text style={[styles.bodyText, {color: accent}]}>正在播放</Text> : null}
                  </Pressable>
                );
              })}
            </ScrollView>
          ) : null}
        </View>
      </Modal>
      <PlayerSubtitleSheet
        visible={subtitleSettingsVisible}
        dark={dark}
        foreground={foreground}
        secondary={secondary}
        accent={accent}
        subtitleDelayDraftSeconds={subtitleDelayDraftSeconds}
        onSubtitleDelayDraftChange={setSubtitleDelayDraftSeconds}
        onSubmitSubtitleDelay={submitSubtitleDelay}
        subtitlePreferenceReady={subtitlePreferenceReady}
        subtitleTracksReady={Boolean(tracks?.subtitleReady)}
        pendingCommandType={pendingCommandType}
        controlStatus={controlStatus}
        nativeGeneration={nativeGeneration}
        aiSubtitles={aiSubtitles}
        onSendCommand={sendCommand}
        onClose={() => closeChildSheet('subtitles')}
        onDismiss={finishChildDismiss}
      />
    </View>
  );
}
