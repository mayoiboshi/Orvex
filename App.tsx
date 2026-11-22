import {loadMiniPlayerEnabled, saveMiniPlayerEnabled} from './src/settings/miniPlayerPreferenceStore';
import {NativeSettings} from './src/settings/NativeSettings';
import {usePlayerPreferencesEditor} from './src/settings/usePlayerPreferencesEditor';
import {SubtitleDirectoryController, subtitleDirectoryContextKey, type SubtitleScanOptions} from './src/subtitles/subtitleDirectoryController';
import {revokeSubtitleDirectoryRootTrust, onSubtitleDirectoryAuthorizationRevoked} from './src/subtitles/subtitleDirectoryTrustStore';
import {CatalogResetRecoveryError, loadCatalogRecords, resetCatalogRecords} from './src/media/catalogReset';
import {OrvexEdgeBackView} from './src/native/OrvexEdgeBackView';
import {LibraryOptionsMenu} from './src/ui/LibraryOptionsMenu';
import {librarySearchMenuMinSize} from './src/ui/libraryGeometry';
import {HomeGlassButton} from './src/ui/HomeGlassButton';
import {allocateProjectionInstance} from './src/media/projectionRevision';
import {OrvexSystemTabs} from './src/native/OrvexSystemTabs';
import {buildHomeViewModel} from './src/home/homeViewModel';
import {HomePage} from './src/home/HomePage';
import {GlassCard, MediaCover, PrimaryButton, SectionHeading} from './src/ui/mediaComponents';
import {getOrvexTheme} from './src/ui/designTokens';
import {SurfaceCard} from './src/ui/surfaces';
import {formatTime, localMediaCaption} from './src/media/displayFormat';
import {styles} from './src/ui/styles';
import {LibraryImportMenu} from './src/ui/LibraryImportMenu';
import {ImportToast, type ImportCounts} from './src/ui/ImportToast';
import {BrandHeading} from './src/ui/BrandHeading';
import {playbackHistoryCaption} from './src/media/playbackDisplay';
import React, { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState, useSyncExternalStore } from 'react';
import Slider from '@react-native-community/slider';
import {
  AccessibilityInfo,
  Alert,
  ActionSheetIOS,
  AppState,
  findNodeHandle,
  Modal,
  Pressable,
  Platform,
  ScrollView,
  StatusBar,
  StyleSheet,
  Switch,
  Text,
  TextInput,
  useColorScheme,
  useWindowDimensions,
  View,
} from 'react-native';
import {
  SafeAreaProvider,
  useSafeAreaInsets,
} from 'react-native-safe-area-context';

import {
  OrvexGlassSurface,
  OrvexGlassSurfaceProvider,
} from './src/native/OrvexGlassSurface';
import {OrvexThumbnail} from './src/native/OrvexThumbnail';
import {
  ThumbnailVisibilityItem,
  ThumbnailVisibilityProvider,
  ThumbnailVisibilityViewport,
} from './src/native/thumbnailVisibility';
import { OrvexSymbol } from './src/native/OrvexSymbol';
import openSourceLicenses from './src/about/openSourceLicenses.json';
import {libraryFileTitle} from './src/media/libraryFileTitle';
import { animeDisplayTitle, parseAnimeFilename } from './src/media/animeFilename';
import {createPlayerBrowserPredicate, playerBrowserMediaTitle} from './src/media/playerBrowserFilter';
import { homeRecentGridLayout } from './src/media/homeRecentGrid';
import {
  OrvexVLCPlayer,
  type PlaybackEvent,
} from './src/native/OrvexVLCPlayer';
import {
  emptyLibraryState,
  addImportedMedia,
  checkpointPlayback,
  isContinuingPlayback,
  type ImportedMedia,
  type LibraryStateV1,
} from './src/media/libraryState';
import {
  setMiniPlaybackFrame,
  useMiniPlaybackFrame,
} from './src/media/miniPlaybackStore';
import {ErrorBoundary} from './src/ui/ErrorBoundary';
import {
  sortLibraryMedia,
  type LibrarySortField,
} from './src/media/librarySort';
import {nextExplicitEpisodeIndex} from './src/media/playbackQueue';
import { saveLibrary } from './src/media/libraryStore';
import {
  emptyFolderLibrary,
  createStableFolderId,
  canReauthorizeFolderRoot,
  findExistingFolderRoot,
  naturalCompare,
  reconcileFolderScan,
  saveFolderLibrary,
  scanFolderTree,
  type FolderEntryV1,
  type FolderLibraryV1,
  type FolderRootV1,
} from './src/media/folderLibrary';
import {folderAccess} from './src/media/folderAccess';
import {canonicalCandidates, ingestReference, pruneRemovedFolderEntries, reconcileFolderMediaBatch, removeReferenceSource, resolveFolderMediaId, type FolderMediaInput} from './src/media/referenceCatalog';
import {attachReferenceAccess, folderCanonicalHint, mediaForFolderEntry, uniqueCanonicalQueue} from './src/media/referenceAccess';
import {loadFileReferenceGrants, removeFileReferenceGrant, saveFileReferenceGrant, type FileReferenceGrant} from './src/media/fileReferenceStore';
import { AnimeMetadataSheet } from './src/metadata/AnimeMetadataSheet';
import { MetadataController, type MetadataControllerSnapshot } from './src/metadata/metadataController';
import { MetadataSettingsControls } from './src/metadata/MetadataSettingsControls';
import {
  buildAnimeLibraryWorks,
  allowedBangumiPosterUrl,
  filterAnimeLibraryMedia,
  getConfirmedAnimeSubject,
  sortAnimeLibraryWorks,
  type AnimeLibraryWork,
} from './src/metadata/metadataLibrary';
import type {AnimeMetadataRecord} from './src/metadata/animeModels';
import {
  loadAppearance,
  saveAppearance,
  type Appearance,
} from './src/settings/appearanceStore';
import { loadShowContinue, saveShowContinue } from './src/settings/homePreferenceStore';
import {
  defaultLibrarySortPreference,
  loadLibrarySortPreference,
  saveLibrarySortPreference,
} from './src/settings/librarySortPreferenceStore';
import {
  loadReduceTransparency,
  saveReduceTransparency,
} from './src/settings/transparencyPreferenceStore';
import {
  getPlayerPreferencesSnapshot,
  loadPlayerPreferences,
  subscribePlayerPreferences,
  updatePlayerPreferences,
  type PlaybackRate,
  type PlayerPreferences,
  type ReopenBehavior,
  type VideoFit,
} from './src/settings/playerPreferenceStore';
import {
  loadSubtitleDelayPreference,
  normalizeSubtitleDelaySeconds,
  saveSubtitleDelayPreference,
} from './src/settings/subtitleDelayPreferenceStore';

type Tab = 'home' | 'library' | 'history' | 'settings';

const tabs: { id: Tab; label: string; icon: string; selectedIcon: string }[] = [
  { id: 'home', label: '首页', icon: 'house', selectedIcon: 'house.fill' },
  { id: 'library', label: '媒体库', icon: 'play.rectangle.on.rectangle', selectedIcon: 'play.rectangle.on.rectangle.fill' },
  { id: 'history', label: '播放记录', icon: 'clock.arrow.circlepath', selectedIcon: 'clock.arrow.circlepath' },
  { id: 'settings', label: '设置', icon: 'gearshape', selectedIcon: 'gearshape.fill' },
];

function libraryPageInset(width: number): number {
  return width < 600 ? 20 : 36;
}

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

function HomeScreen({ systemDark }: { systemDark: boolean }) {
  const insets = useSafeAreaInsets();
  const { width, height, fontScale } = useWindowDimensions();
  const portraitPlayer = Platform.OS === 'ios' && !Platform.isPad && height >= width;
  const wide = width >= 760;
  const systemTabs = Platform.OS === 'ios' && !Platform.isPad;
  const [settingsDepth, setSettingsDepth] = useState(0);
  const [nativeTabInset, setNativeTabInset] = useState(0);
  const [tabBarHeight, setTabBarHeight] = useState(wide ? 56 : 72);
  const [miniPlayerHeight, setMiniPlayerHeight] = useState(80);
  const recentGridLayout = homeRecentGridLayout(width, fontScale);
  const recentCardWidth = recentGridLayout.cardWidth;
  const [tab, setTab] = useState<Tab>('home');
  const [compactLibrary, setCompactLibrary] = useState(false);
  const [libraryWorkView, setLibraryWorkView] = useState(false);
  const [selectedWorkKey, setSelectedWorkKey] = useState<string | null>(null);
  const [librarySort, setLibrarySort] = useState(defaultLibrarySortPreference);
  const pageInset =
    tab === 'library'
      ? libraryPageInset(width)
      : Math.min(48, Math.max(16, width * 0.04));
  const [query, setQuery] = useState('');
  const [onlyUnplayed, setOnlyUnplayed] = useState(false);
  const [appearance, setAppearance] = useState<Appearance>('system');
  const [appearanceIssue, setAppearanceIssue] = useState('');
  const [showContinue, setShowContinue] = useState(true);
  const [homeCustomizeVisible, setHomeCustomizeVisible] = useState(false);
  const sharedPreferences = useSyncExternalStore(
    subscribePlayerPreferences,
    getPlayerPreferencesSnapshot,
    getPlayerPreferencesSnapshot,
  );
  const reopenBehavior: ReopenBehavior = sharedPreferences.reopen ?? 'resume';
  const autoNext = sharedPreferences.autoNext;
  const touchGestures = sharedPreferences.touchGestures;
  const [reduceTransparency, setReduceTransparency] = useState(false);
  const [systemReduceTransparency, setSystemReduceTransparency] = useState(false);
  const [transparencyPreferenceIssue, setTransparencyPreferenceIssue] = useState('');
  const [homePreferenceIssue, setHomePreferenceIssue] = useState('');
  const [playerOpen, setPlayerOpen] = useState(false);
  const playerOpenRef = useRef(false);
  function setPlayerPresentation(open: boolean) {
    playerOpenRef.current = open;
    setPlayerOpen(open);
  }
  const [miniPlayerEnabled, setMiniPlayerEnabled] = useState(true);
  const [miniPlayerReady, setMiniPlayerReady] = useState(false);
  const [miniPlayerIssue, setMiniPlayerIssue] = useState('');
  const miniPreferenceRevision = useRef(0);
  const [library, setLibrary] = useState<LibraryStateV1>(emptyLibraryState);
  const [folderIndex, setFolderIndex] = useState<FolderLibraryV1>({schemaVersion: 1, roots: [], entries: []});
  const [referenceGrants, setReferenceGrants] = useState<Record<string, FileReferenceGrant>>({});
  const referenceGrantsRef = useRef<Record<string, FileReferenceGrant>>({});
  const catalogMutationQueue = useRef<Promise<unknown>>(Promise.resolve());
  const referencePickerBusy = useRef(false);
  const catalogPublishing = useRef(false);
  const referenceStoreHealthy = useRef(true);
  const referenceOpenSequence = useRef(0);
  const [importToast, setImportToast] = useState<ImportCounts | null>(null);
  const expireImportToast = useCallback((counts: ImportCounts) => {
    setImportToast(current => current === counts ? null : current);
  }, []);
  const [folderBusy, setFolderBusy] = useState(false);
  const [folderIssue, setFolderIssue] = useState('');
  const [folderScanProgress, setFolderScanProgress] = useState<{rootId: string; folders: number; videos: number} | null>(null);
  const [libraryReady, setLibraryReady] = useState(false);
  const [metadataController] = useState(() => new MetadataController());
  const [metadataSnapshot, setMetadataSnapshot] = useState<MetadataControllerSnapshot>(() => metadataController.getSnapshot());
  const libraryMediaWithFolderGrants = useMemo(() => library.media.map(media =>
    attachReferenceAccess(media, library, folderIndex, referenceGrants)), [folderIndex, library, referenceGrants]);
  const joinedFolderEntries = useMemo(() => folderIndex.entries.map(entry => ({...entry,
    mediaId: resolveFolderMediaId(library, entry.rootId, entry.id) ?? entry.id,
  })), [folderIndex.entries, library]);
  const availableLibraryMedia = useMemo(
    () => libraryMediaWithFolderGrants.filter(media => media.available !== false),
    [libraryMediaWithFolderGrants],
  );
  const currentWorks = useMemo(
    () => tab === 'library'
      ? buildAnimeLibraryWorks(availableLibraryMedia, metadataSnapshot.state.records, {groupLocalEpisodes: true})
      : buildAnimeLibraryWorks(library.media, metadataSnapshot.state.records),
    [tab, availableLibraryMedia, library.media, metadataSnapshot.state.records],
  );
  const selectedWork = selectedWorkKey
    ? currentWorks.find(work => work.key === selectedWorkKey) ?? null
    : null;
  const [metadataReady, setMetadataReady] = useState(false);
  const [metadataInitError, setMetadataInitError] = useState('');
  const [metadataInitAttempt, setMetadataInitAttempt] = useState(0);
  const [metadataTarget, setMetadataTarget] = useState<ImportedMedia[] | null>(null);
  const metadataInitializedRef = useRef(false);
  const metadataInitPromiseRef = useRef<Promise<void> | null>(null);
  const [storageIssue, setStorageIssue] = useState('');
  const [playbackRequest, setPlaybackRequest] = useState<{
    media: ImportedMedia;
    positionMs: number;
    sessionId: string;
    queue?: ImportedMedia[];
    queueIndex?: number;
    queueKind?: 'folder-directory' | 'collection';
  } | null>(null);
  const [miniTransportRequest, setMiniTransportRequest] = useState<{
    id: number;
    sessionId: string;
    playing: boolean;
  } | null>(null);
  const [activePlayerMedia, setActivePlayerMedia] = useState<ImportedMedia | null>(null);
  const libraryRef = useRef(library);
  const folderIndexRef = useRef(folderIndex);
  const folderOperationRef = useRef(0);
  const folderCancellationRef = useRef<number | null>(null);
  const libraryReadyRef = useRef(false);
  const queuedEventsRef = useRef<PlaybackEvent[]>([]);
  const currentSessionIdRef = useRef<string | null>(null);
  const latestFrameRef = useRef<PlaybackEvent | null>(null);
  const completedSessionRef = useRef<string | null>(null);
  const observedPlayingRef = useRef<boolean | null>(null);
  const lastPersistAtRef = useRef(0);
  const appForegroundRef = useRef(AppState.currentState !== 'background' && AppState.currentState !== 'inactive');
  const persistQueueRef = useRef<Promise<void>>(Promise.resolve());
  const catalogEpochRef = useRef(0);
  const catalogResetLock = useRef(false);
  const catalogResetRunning = useRef(false);
  const [catalogResetBusy, setCatalogResetBusy] = useState(false);
  const [catalogResetMessage, setCatalogResetMessage] = useState('');
  const playbackCallbackEpoch = catalogEpochRef.current;
  const appearanceQueueRef = useRef<Promise<void>>(Promise.resolve());
  const appearanceRevisionRef = useRef(0);
  const homePreferenceQueueRef = useRef<Promise<void>>(Promise.resolve());
  const homePreferenceRevisionRef = useRef(0);
  const transparencyQueueRef = useRef<Promise<void>>(Promise.resolve());
  const transparencyRevisionRef = useRef(0);
  const librarySortQueueRef = useRef<Promise<void>>(Promise.resolve());
  const librarySortRevisionRef = useRef(0);
  const sequenceRef = useRef(0);
  const miniTransportSequenceRef = useRef(0);
  const dark = appearance === 'system' ? systemDark : appearance === 'dark';
  const theme = getOrvexTheme(dark);
  const foreground = theme.label;
  const secondary = theme.labelSecondary;
  const accent = theme.accent;

  useEffect(() => {
    if (selectedWorkKey && !selectedWork) setSelectedWorkKey(null);
  }, [selectedWorkKey, selectedWork]);

  useEffect(() => {
    const unsubscribe = metadataController.subscribe(() => setMetadataSnapshot(metadataController.getSnapshot()));
    return () => {
      unsubscribe();
      metadataController.cancel();
    };
  }, [metadataController]);

  useEffect(() => {
    if (!libraryReady) return;
    if (!metadataInitializedRef.current) {
      metadataInitializedRef.current = true;
      metadataInitPromiseRef.current = metadataController.initialize(library.media)
        .then(() => { setMetadataReady(true); setMetadataInitError(''); })
        .catch(error => {
          metadataInitializedRef.current = false;
          metadataInitPromiseRef.current = null;
          setMetadataInitError(error instanceof Error ? error.message : '本地资料读取失败。');
        });
      return;
    }
    metadataInitPromiseRef.current?.then(() => metadataController.updateMedia(library.media)).catch(() => undefined);
  }, [libraryReady, library.media, metadataController, metadataInitAttempt]);

  function openMetadata(media: ImportedMedia[]) {
    if (!metadataReady) {
      Alert.alert('资料暂不可用', metadataInitError || '本地 Bangumi 资料初始化完成后即可查看或更正。');
      return;
    }
    setMetadataTarget(media);
  }

  useEffect(() => {
    let active = true;
    const revision = appearanceRevisionRef.current;
    loadAppearance()
      .then(savedAppearance => {
        if (active && appearanceRevisionRef.current === revision) {
          setAppearance(savedAppearance);
        }
      })
      .catch(() => {
        if (active) {
          setAppearanceIssue('外观偏好读取失败；当前按系统外观显示。');
        }
      });
    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    loadPlayerPreferences().catch(() => undefined);
  }, []);

  useEffect(() => {
    let active = true;
    let accessibilityRevision = 0;
    const refreshSystemPreference = () => {
      const revision = accessibilityRevision;
      AccessibilityInfo.isReduceTransparencyEnabled()
        .then(enabled => {
          if (active && accessibilityRevision === revision) {
            setSystemReduceTransparency(enabled);
          }
        })
        .catch(() => {
          if (active && accessibilityRevision === revision) {
            setSystemReduceTransparency(false);
          }
        });
    };

    refreshSystemPreference();
    const accessibilitySubscription = AccessibilityInfo.addEventListener(
      'reduceTransparencyChanged',
      enabled => {
        accessibilityRevision += 1;
        setSystemReduceTransparency(enabled);
      },
    );
    const appStateSubscription = AppState.addEventListener('change', state => {
      if (state === 'active') refreshSystemPreference();
    });
    return () => {
      active = false;
      accessibilitySubscription.remove();
      appStateSubscription.remove();
    };
  }, []);

  useEffect(() => {
    let active = true;
    const revision = transparencyRevisionRef.current;
    loadReduceTransparency()
      .then(savedValue => {
        if (active && transparencyRevisionRef.current === revision) {
          setReduceTransparency(savedValue);
        }
      })
      .catch(() => undefined);
    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    let active = true;
    const revision = homePreferenceRevisionRef.current;
    loadShowContinue()
      .then(savedValue => {
        if (active && homePreferenceRevisionRef.current === revision) {
          setShowContinue(savedValue);
        }
      })
      .catch(() => {
        if (active && homePreferenceRevisionRef.current === revision) {
          setHomePreferenceIssue('首页偏好读取失败；当前仍显示继续观看。');
        }
      });
    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    let active = true;
    const revision = librarySortRevisionRef.current;
    loadLibrarySortPreference()
      .then(saved => {
        if (active && librarySortRevisionRef.current === revision) {
          setLibrarySort(saved);
        }
      })
      .catch(() => undefined);
    return () => {
      active = false;
    };
  }, []);

  function changeLibrarySort(next: typeof librarySort) {
    librarySortRevisionRef.current += 1;
    const revision = librarySortRevisionRef.current;
    setLibrarySort(next);
    librarySortQueueRef.current = librarySortQueueRef.current
      .catch(() => undefined)
      .then(() => saveLibrarySortPreference(next))
      .catch(() => {
        if (librarySortRevisionRef.current === revision) {
          Alert.alert('排序偏好未能保存', '请检查设备可用空间后重试。');
        }
      });
  }

  function changeReopenBehavior(behavior: ReopenBehavior) {
    if (getPlayerPreferencesSnapshot().reopen !== behavior) {
      updatePlayerPreferences({reopen: behavior}).catch(() => undefined);
    }
  }

  function changeAutoNext(enabled: boolean) {
    if (getPlayerPreferencesSnapshot().autoNext !== enabled) {
      updatePlayerPreferences({autoNext: enabled}).catch(() => undefined);
    }
  }

  function changeTouchGestures(enabled: boolean) {
    if (getPlayerPreferencesSnapshot().touchGestures !== enabled) {
      updatePlayerPreferences({touchGestures: enabled}).catch(() => undefined);
    }
  }

  function checkpointPlaybackBeforeSwitch() {
    const request = playbackRequest;
    const latest = latestFrameRef.current;
    if (
      !request || !latest || latest.type === 'ended' ||
      latest.sessionId !== currentSessionIdRef.current ||
      latest.mediaId !== request.media.id ||
      latest.positionMs === undefined || latest.durationMs === undefined ||
      latest.durationMs <= 0
    ) return;
    updateLibrary(checkpointPlayback(libraryRef.current, {
      mediaId: latest.mediaId,
      positionMs: latest.positionMs,
      durationMs: latest.durationMs,
      updatedAtMs: Date.now(),
    }));
  }

  function changeAppearance(next: Appearance) {
    appearanceRevisionRef.current += 1;
    const revision = appearanceRevisionRef.current;
    setAppearance(next);
    setAppearanceIssue('');
    appearanceQueueRef.current = appearanceQueueRef.current
      .catch(() => undefined)
      .then(() => saveAppearance(next))
      .then(() => {
        if (appearanceRevisionRef.current === revision) {
          setAppearanceIssue('');
        }
      })
      .catch(() => {
        if (appearanceRevisionRef.current === revision) {
          setAppearanceIssue('外观偏好保存失败；请检查设备可用空间后重试。');
        }
      });
  }

  function changeShowContinue(next: boolean) {
    homePreferenceRevisionRef.current += 1;
    const revision = homePreferenceRevisionRef.current;
    setShowContinue(next);
    setHomePreferenceIssue('');
    homePreferenceQueueRef.current = homePreferenceQueueRef.current
      .catch(() => undefined)
      .then(() => saveShowContinue(next))
      .then(() => {
        if (homePreferenceRevisionRef.current === revision) {
          setHomePreferenceIssue('');
        }
      })
      .catch(() => {
        if (homePreferenceRevisionRef.current === revision) {
          setHomePreferenceIssue('首页偏好保存失败；请检查设备可用空间后重试。');
        }
      });
  }

  function changeReduceTransparency(next: boolean) {
    transparencyRevisionRef.current += 1;
    const revision = transparencyRevisionRef.current;
    setReduceTransparency(next);
    setTransparencyPreferenceIssue('');
    transparencyQueueRef.current = transparencyQueueRef.current
      .catch(() => undefined)
      .then(() => saveReduceTransparency(next))
      .then(() => {
        if (transparencyRevisionRef.current === revision) {
          setTransparencyPreferenceIssue('');
        }
      })
      .catch(() => {
        if (transparencyRevisionRef.current === revision) {
          setTransparencyPreferenceIssue('偏好保存失败；请检查设备可用空间后重试。');
        }
      });
  }

  useEffect(() => {
    let active = true;
    const loadEpoch = catalogEpochRef.current;
    loadCatalogRecords().then(async catalogs => {
      let grants: Record<string, FileReferenceGrant> = {};
      try {grants = await loadFileReferenceGrants();} catch {
        referenceStoreHealthy.current = false;
        setStorageIssue('文件引用授权暂不可读取；已有复制视频与文件夹仍可使用。');
      }
      return {catalogs, grants};
    })
      .then(async ({catalogs: [snapshot, folderSnapshot], grants}) => {
        if (!active || loadEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
        referenceGrantsRef.current = grants; setReferenceGrants(grants);
        folderIndexRef.current = folderSnapshot;
        setFolderIndex(folderSnapshot);
        libraryRef.current = snapshot;
        const batchInputs: FolderMediaInput[] = [];
        for (const entry of folderSnapshot.entries) {
          if (entry.directory) continue;
          const verifiedMatchMediaId = resolveFolderMediaId(snapshot, entry.rootId, entry.id) ? undefined : await verifyCandidate(folderCanonicalHint(entry));
          if (!active || loadEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
          batchInputs.push({rootId: entry.rootId, entryId: entry.id,
            path: entry.path, name: entry.path.split('/').pop() ?? entry.path,
            importedAtMs: entry.modifiedAtMs, available: entry.available,
            canonicalIdentity: folderCanonicalHint(entry), verifiedMatchMediaId});
        }
        const merged = reconcileFolderMediaBatch(snapshot, batchInputs).state;
        libraryRef.current = merged;
        setLibrary(merged);
        if (JSON.stringify(merged) !== JSON.stringify(snapshot)) persistSnapshot(merged);
        libraryReadyRef.current = true;
        setLibraryReady(true);
        const queued = queuedEventsRef.current.splice(0);
        queued.forEach(event => handlePlaybackEventRef.current(event));
      })
      .catch(error => {
        if (!active || loadEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
        catalogResetLock.current = true;
        setCatalogResetMessage(error instanceof CatalogResetRecoveryError
          ? '上次已确认的清空尚未完成，可重试清空记录；记录操作已暂停。'
          : '媒体记录读取失败，未更改记录；请重启应用重试。');
        setStorageIssue('媒体库读取失败；未覆盖已有记录。');
        const queued = queuedEventsRef.current.splice(0);
        queued.forEach(event => handlePlaybackEventRef.current(event));
      });
    return () => {
      active = false;
    };
  }, []);

  function persistSnapshot(snapshot: LibraryStateV1) {
    if (catalogResetLock.current) return;
    persistQueueRef.current = persistQueueRef.current
      .catch(() => undefined)
      .then(() => saveLibrary(snapshot))
      .catch(() => setStorageIssue('播放记录保存失败；请检查设备可用空间。'));
  }

  function updateLibrary(next: LibraryStateV1) {
    if (catalogResetLock.current || catalogPublishing.current) return;
    libraryRef.current = next;
    setLibrary(next);
    persistSnapshot(next);
  }

  function updateFolderIndex(next: FolderLibraryV1) {
    if (catalogResetLock.current) return;
    folderIndexRef.current = next;
    setFolderIndex(next);
    saveFolderLibrary(next).catch(() => setFolderIssue('文件夹索引保存失败，请检查设备可用空间。'));
  }

  function serializeCatalog<T>(action: () => Promise<T>): Promise<T> {
    const result = catalogMutationQueue.current.catch(() => undefined).then(action);
    catalogMutationQueue.current = result;
    return result;
  }

  async function verifyCandidate(identity?: string): Promise<string | undefined> {
    const verificationEpoch = catalogEpochRef.current;
    const candidates = canonicalCandidates(libraryRef.current, identity);
    if (!identity || candidates.length !== 1) return undefined;
    const mediaId = candidates[0];
    for (const source of libraryRef.current.catalogSources ?? []) {
      if (source.mediaId !== mediaId || source.canonicalIdentity !== identity) continue;
      try {
        if (source.kind === 'reference') {
          const grant = referenceGrantsRef.current[source.sourceId];
          if (!grant) continue;
          const inspected = await folderAccess.inspectFileReference(grant.grant, identity);
          if (inspected.canonicalIdentity !== identity) continue;
          if (verificationEpoch !== catalogEpochRef.current || catalogResetLock.current) return undefined;
          await saveFileReferenceGrant(source.sourceId, inspected);
          if (verificationEpoch !== catalogEpochRef.current || catalogResetLock.current) return undefined;
          referenceGrantsRef.current = {...referenceGrantsRef.current, [source.sourceId]: inspected};
          setReferenceGrants(referenceGrantsRef.current);
          return mediaId;
        }
        const root = folderIndexRef.current.roots.find(row => row.id === source.rootId);
        const entry = folderIndexRef.current.entries.find(row => row.rootId === source.rootId && row.id === source.entryId && !row.directory);
        if (!root || !entry) continue;
        const lease = await folderAccess.acquire(root.grant);
        try {
          const parts = entry.path.split('/'); const name = parts.pop();
          const children = await folderAccess.list(lease.handle, parts.join('/'));
          const matches = children.filter(row => !row.directory && !row.error && row.canonicalIdentity === identity);
          if (matches.length === 1 && matches[0].name === name && verificationEpoch === catalogEpochRef.current && !catalogResetLock.current) return mediaId;
        } finally {await folderAccess.release(lease.handle);}
      } catch { /* Unavailable candidates never authorize a merge. */ }
    }
    return undefined;
  }

  async function publishCatalog(next: LibraryStateV1, epoch: number) {
    if (epoch !== catalogEpochRef.current || catalogResetLock.current) return false;
    catalogPublishing.current = true;
    try {
      await persistQueueRef.current;
      if (epoch !== catalogEpochRef.current || catalogResetLock.current) return false;
      // Events are held only across this durable write; their checkpoints apply afterwards.
      const snapshot = {...next, history: libraryRef.current.history};
      await saveLibrary(snapshot);
      if (epoch !== catalogEpochRef.current || catalogResetLock.current) return false;
      libraryRef.current = snapshot; setLibrary(snapshot);
      return true;
    } finally {
      catalogPublishing.current = false;
      const pending = queuedEventsRef.current.splice(0);
      pending.forEach(event => handlePlaybackEventRef.current(event));
    }
  }

  async function pickVideoReference() {
    if (referencePickerBusy.current || catalogResetLock.current || !libraryReadyRef.current) return;
    if (!referenceStoreHealthy.current) {Alert.alert('引用授权不可用', '请先恢复授权存储，再添加新引用。已有记录未更改。'); return;}
    referencePickerBusy.current = true;
    const epoch = catalogEpochRef.current;
    const openSequence = referenceOpenSequence.current;
    const isCurrent = () => epoch === catalogEpochRef.current &&
      openSequence === referenceOpenSequence.current && !catalogResetLock.current;
    try {
      const selected = await folderAccess.pickFileReference();
      if (!selected || !isCurrent()) return;
      const imported = await serializeCatalog(async () => {
        if (!isCurrent()) return undefined;
        const verifiedMatchMediaId = await verifyCandidate(selected.canonicalIdentity);
        if (!isCurrent()) return undefined;
        const existing = verifiedMatchMediaId ? libraryRef.current.catalogSources?.find(source =>
          source.kind === 'reference' && source.mediaId === verifiedMatchMediaId && source.canonicalIdentity === selected.canonicalIdentity) : undefined;
        const sourceId = existing?.kind === 'reference' ? existing.sourceId : createStableFolderId();
        await saveFileReferenceGrant(sourceId, selected);
        if (epoch !== catalogEpochRef.current || catalogResetLock.current) return undefined;
        const result = ingestReference(libraryRef.current, {sourceId, proposedMediaId: createStableFolderId(),
          name: selected.name, importedAtMs: Date.now(), canonicalIdentity: selected.canonicalIdentity, verifiedMatchMediaId});
        const wasImported = libraryRef.current.media.some(item => item.id === result.mediaId);
        if (!await publishCatalog(result.state, epoch)) return undefined;
        referenceGrantsRef.current = {...referenceGrantsRef.current, [sourceId]: selected};
        setReferenceGrants(referenceGrantsRef.current);
        return {added: wasImported ? 0 : 1, alreadyImported: wasImported ? 1 : 0};
      });
      if (imported && isCurrent()) setImportToast(imported);
    } catch {if (isCurrent()) Alert.alert('未能添加视频引用', '未复制或删除视频。请确认原文件可访问后重试。');}
    finally {referencePickerBusy.current = false;}
  }

  async function scanFolderRoot(root: FolderRootV1, showImportToast = false) {
    if (catalogResetLock.current) return;
    const operation = ++folderOperationRef.current;
    folderCancellationRef.current = null;
    setFolderBusy(true);
    setFolderIssue('');
    let lease: {handle: string; grant?: string; identity?: string} | undefined;
    try {
      lease = await folderAccess.acquire(root.grant);
      if (folderOperationRef.current !== operation) return;
      const activeRoot: FolderRootV1 = {
        ...root,
        ...(lease.grant ? {grant: lease.grant} : {}),
        ...(lease.identity ? {identity: lease.identity} : {}),
        issue: undefined,
      };
      const scan = await scanFolderTree(
        lease.handle,
        folderAccess.list,
        () => folderOperationRef.current !== operation,
        (folders, videos) => {
          if (folderOperationRef.current === operation) setFolderScanProgress({rootId: root.id, folders, videos});
        },
      );
      const cancelledByUser = scan.cancelled && folderCancellationRef.current === operation &&
        folderOperationRef.current === operation + 1;
      if ((scan.cancelled && !cancelledByUser) || (folderOperationRef.current !== operation && !cancelledByUser)) return;
      const previous = folderIndexRef.current.entries;
      const previousRoot = folderIndexRef.current.roots.find(item => item.id === root.id);
      const entries = reconcileFolderScan(root.id, previous, scan.entries, scan.failedPaths, undefined, cancelledByUser);
      const nextIndex: FolderLibraryV1 = {
        schemaVersion: 1,
        roots: folderIndexRef.current.roots.map(item => item.id === root.id
          ? cancelledByUser
            ? {...activeRoot, ...(previousRoot?.scannedAtMs === undefined ? {} : {scannedAtMs: previousRoot.scannedAtMs}), issue: '扫描已取消；已保留已发现条目和未访问条目。'}
            : {...activeRoot, scannedAtMs: Date.now(), ...(scan.failedPaths.length ? {issue: `${scan.failedPaths.length} 个目录无法读取`} : {})}
          : item),
        entries,
      };
      const epoch = catalogEpochRef.current;
      const publicationOperation = folderOperationRef.current;
      await serializeCatalog(async () => {
        if (epoch !== catalogEpochRef.current || catalogResetLock.current || folderOperationRef.current !== publicationOperation) return;
        const committedIndex = {...nextIndex,
          roots: folderIndexRef.current.roots.map(item => item.id === root.id ? nextIndex.roots.find(row => row.id === root.id)! : item),
          entries: [...folderIndexRef.current.entries.filter(item => item.rootId !== root.id), ...nextIndex.entries.filter(item => item.rootId === root.id)]};
        await saveFolderLibrary(committedIndex);
        if (epoch !== catalogEpochRef.current || catalogResetLock.current || folderOperationRef.current !== publicationOperation) return;
        folderIndexRef.current = committedIndex; setFolderIndex(committedIndex);
        let nextLibrary = libraryRef.current;
        const shouldReport = showImportToast && !cancelledByUser && scan.failedPaths.length === 0;
        const observedPaths = shouldReport ? new Set(scan.entries.filter(row => !row.raw.directory).map(row => row.path)) : undefined;
        const previousIds = shouldReport ? new Set(nextLibrary.media.map(row => row.id)) : undefined;
        const batchInputs: FolderMediaInput[] = [];
        const observedEntryIds = new Set<string>();
        for (const entry of entries) {
          if (entry.rootId !== root.id || entry.directory) continue;
          const verifiedMatchMediaId = resolveFolderMediaId(nextLibrary, root.id, entry.id) ? undefined : await verifyCandidate(folderCanonicalHint(entry));
          if (epoch !== catalogEpochRef.current || catalogResetLock.current || folderOperationRef.current !== publicationOperation) return;
          batchInputs.push({rootId: root.id, entryId: entry.id,
            path: entry.path, name: entry.path.split('/').pop() ?? entry.path,
            importedAtMs: entry.modifiedAtMs, available: entry.available,
            canonicalIdentity: folderCanonicalHint(entry), verifiedMatchMediaId});
          if (entry.available && observedPaths?.has(entry.path)) observedEntryIds.add(entry.id);
        }
        const batchResult = reconcileFolderMediaBatch(nextLibrary, batchInputs);
        nextLibrary = batchResult.state;
        const observedMediaIds = new Set<string>();
        for (const entryId of observedEntryIds) {
          const mediaId = batchResult.mediaIds.get(entryId);
          if (mediaId) observedMediaIds.add(mediaId);
        }
        const activeEntryIds = new Set(entries.filter(entry => entry.rootId === root.id).map(entry => entry.id));
        nextLibrary = pruneRemovedFolderEntries(nextLibrary, root.id, activeEntryIds);
        if (await publishCatalog(nextLibrary, epoch) && previousIds &&
            epoch === catalogEpochRef.current && folderOperationRef.current === operation) {
          const alreadyImported = [...observedMediaIds].filter(id => previousIds.has(id)).length;
          setImportToast({added: observedMediaIds.size - alreadyImported, alreadyImported});
        }
      });
      if (cancelledByUser) setFolderIssue('扫描已取消；已保留已发现条目和未访问条目。');
      else if (scan.failedPaths.length) setFolderIssue(`扫描完成，但 ${scan.failedPaths.length} 个目录读取失败。`);
    } catch (error) {
      if (folderOperationRef.current === operation) {
        const message = error instanceof Error ? error.message : '目录访问失败';
        const nextIndex = {
          ...folderIndexRef.current,
          roots: folderIndexRef.current.roots.map(item => item.id === root.id ? {...item, issue: message} : item),
        };
        updateFolderIndex(nextIndex);
        setFolderIssue(`${root.name} 无法访问，请重新授权：${message}`);
      }
    } finally {
      if (lease) folderAccess.release(lease.handle).catch(() => undefined);
      if (folderCancellationRef.current === operation) folderCancellationRef.current = null;
      if (folderOperationRef.current === operation) {
        setFolderBusy(false);
        setFolderScanProgress(null);
      }
    }
  }

  function cancelFolderScan() {
    folderCancellationRef.current = folderOperationRef.current;
    folderOperationRef.current += 1;
    setFolderBusy(false);
    setFolderScanProgress(null);
  }

  async function addFolderRoot() {
    if (catalogResetLock.current) return;
    const operationEpoch = catalogEpochRef.current;
    try {
      const selected = await folderAccess.pick();
      if (!selected || operationEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
      const duplicate = findExistingFolderRoot(folderIndexRef.current.roots, selected);
      if (duplicate) {
        setFolderIssue(`“${duplicate.name}” 已在文件夹媒体库中，将重新扫描现有授权。`);
        await scanFolderRoot(duplicate, true);
        return;
      }
      const root: FolderRootV1 = {
        id: createStableFolderId(),
        name: selected.name,
        grant: selected.grant,
        ...(selected.identity ? {identity: selected.identity} : {}),
      };
      const nextIndex = {...folderIndexRef.current, roots: [...folderIndexRef.current.roots, root]};
      updateFolderIndex(nextIndex);
      await scanFolderRoot(root, true);
    } catch (error) {
      setFolderIssue(error instanceof Error ? error.message : '无法添加文件夹');
    }
  }

  async function reauthorizeFolderRoot(root: FolderRootV1) {
    if (catalogResetLock.current) return;
    const operationEpoch = catalogEpochRef.current;
    try {
      const selected = await folderAccess.pick();
      if (!selected || operationEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
      if (!canReauthorizeFolderRoot(root, selected)) {
        setFolderIssue('所选文件夹与原授权位置不同，未替换现有授权。');
        return;
      }
      await revokeSubtitleDirectoryRootTrust(root.id);
      if (operationEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
      const updated = {...root, name: selected.name, grant: selected.grant, ...(selected.identity ? {identity: selected.identity} : {}), issue: undefined};
      updateFolderIndex({...folderIndexRef.current, roots: folderIndexRef.current.roots.map(item => item.id === root.id ? updated : item)});
      await scanFolderRoot(updated);
    } catch (error) {
      setFolderIssue(error instanceof Error ? error.message : '重新授权失败');
    }
  }

  async function removeDeadReferenceMedia(mediaId: string, sourceId?: string) {
    if (catalogResetLock.current) return;
    const operationEpoch = catalogEpochRef.current;
    await serializeCatalog(async () => {
      if (operationEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
      if (sourceId) {
        await removeFileReferenceGrant(sourceId).catch(() => undefined);
        if (operationEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
        if (sourceId in referenceGrantsRef.current) {
          const rest = {...referenceGrantsRef.current};
          delete rest[sourceId];
          referenceGrantsRef.current = rest;
          setReferenceGrants(rest);
        }
      }
      const nextLibrary = removeReferenceSource(libraryRef.current, mediaId, sourceId);
      await publishCatalog(nextLibrary, operationEpoch);
    });
  }

  async function removeFolderRoot(root: FolderRootV1) {
    if (catalogResetLock.current || folderBusy) return;
    const operation = ++folderOperationRef.current;
    const operationEpoch = catalogEpochRef.current;
    setFolderBusy(true);
    setFolderIssue('');
    try {
      await revokeSubtitleDirectoryRootTrust(root.id);
      await serializeCatalog(async () => {
        if (operationEpoch !== catalogEpochRef.current || catalogResetLock.current || folderOperationRef.current !== operation) return;
        const nextIndex: FolderLibraryV1 = {
          schemaVersion: 1,
          roots: folderIndexRef.current.roots.filter(item => item.id !== root.id),
          entries: folderIndexRef.current.entries.filter(item => item.rootId !== root.id),
        };
        await saveFolderLibrary(nextIndex);
        if (operationEpoch !== catalogEpochRef.current || catalogResetLock.current || folderOperationRef.current !== operation) return;
        folderIndexRef.current = nextIndex;
        setFolderIndex(nextIndex);
        const nextLibrary = pruneRemovedFolderEntries(libraryRef.current, root.id, new Set());
        await publishCatalog(nextLibrary, operationEpoch);
      });
    } catch (error) {
      if (folderOperationRef.current === operation) {
        setFolderIssue(error instanceof Error ? error.message : '移除文件夹失败');
      }
    } finally {
      if (folderOperationRef.current === operation) setFolderBusy(false);
    }
  }

  const handlePlaybackEventRef = useRef<(event: PlaybackEvent) => void>(() => {});
  handlePlaybackEventRef.current = event => {
    if (catalogResetLock.current) return;
    if (!libraryReadyRef.current || catalogPublishing.current) {
      queuedEventsRef.current.push(event);
      return;
    }

    if (event.type === 'fileReferenceRequested') {pickVideoReference(); return;}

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
      updateLibrary(addImportedMedia(libraryRef.current, media));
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
      const priorDuration = libraryRef.current.history.find(row => row.mediaId === event.mediaId)?.durationMs ?? 0;
      const duration = Number.isFinite(event.durationMs) && (event.durationMs ?? 0) > 0 ? event.durationMs! : priorDuration;
      event = {...event, positionMs: 0, durationMs: duration, isPlaying: false};
    }
    if (event.positionMs === undefined || event.durationMs === undefined) return;

    if (event.type === 'portraitActionRequested' &&
        event.mediaId !== (playbackRequest?.media.id ?? activePlayerMedia?.id)) return;
    // Observation and checkpoint eligibility are separate: pending resume still
    // updates transport UI, but cannot erase the last confirmed playback frame.
    if (event.type !== 'portraitActionRequested') {
      if (typeof event.isPlaying === 'boolean') observedPlayingRef.current = event.isPlaying;
      setMiniPlaybackFrame(event);
    }
    if (!Number.isFinite(event.positionMs) || !Number.isFinite(event.durationMs) ||
        event.positionMs < 0 || (event.durationMs <= 0 && event.type !== 'ended')) return;
    latestFrameRef.current = event;

    const ended = event.type === 'ended';
    const now = Date.now();
    const shouldPersist =
      ended || event.type === 'paused' || now - lastPersistAtRef.current >= 5000;
    const next = checkpointPlayback(libraryRef.current, {
      mediaId: event.mediaId!,
      positionMs: event.positionMs,
      durationMs: event.durationMs,
      updatedAtMs: now,
      ended,
    });
    libraryRef.current = next;
    if (shouldPersist) {
      lastPersistAtRef.current = now;
      setLibrary(next);
      persistSnapshot(next);
    }

    const queue = playbackRequest?.queue;
    const queueIndex = playbackRequest?.queueIndex;
    if (
      ended && autoNext && playerOpenRef.current && appForegroundRef.current &&
      queue && queueIndex !== undefined &&
      playbackRequest?.media.id === event.mediaId &&
      currentSessionIdRef.current === event.sessionId
    ) {
      const nextIndex = nextExplicitEpisodeIndex(queue, queueIndex);
      if (nextIndex !== null) {
        openPlayer(queue[nextIndex], undefined, queue, nextIndex, true, playbackRequest.queueKind);
      }
    }
  };

  useEffect(() => {
    const subscription = AppState.addEventListener('change', state => {
      appForegroundRef.current = state === 'active';
      if (catalogResetLock.current || catalogPublishing.current) return;
      if (state === 'active') return;
      const latest = latestFrameRef.current;
      if (!latest?.mediaId || latest.durationMs === undefined || latest.positionMs === undefined) {
        return;
      }
      if (latest.type === 'ended' || completedSessionRef.current === latest.sessionId) return;
      const next = checkpointPlayback(libraryRef.current, {
        mediaId: latest.mediaId,
        positionMs: latest.positionMs,
        durationMs: latest.durationMs,
        updatedAtMs: Date.now(),
      });
      libraryRef.current = next;
      persistSnapshot(next);
    });
    return () => subscription.remove();
  }, []);

  function openPlayer(
    media: ImportedMedia,
    positionMs?: number,
    queue?: ImportedMedia[],
    queueIndex?: number,
    queueMove = false,
    queueKind?: 'folder-directory' | 'collection',
    referenceVerified = false,
  ) {
    if (catalogResetLock.current) return;
    if (!referenceVerified) referenceOpenSequence.current += 1;
    if (media.sourceKind && !referenceVerified) {
      const row = libraryRef.current.media.find(item => item.id === media.id) ?? media;
      const resolved = attachReferenceAccess(row, libraryRef.current, folderIndexRef.current, referenceGrantsRef.current);
      if (resolved.fileGrant && resolved.referenceSourceId) {
        const attempt = ++referenceOpenSequence.current, epoch = catalogEpochRef.current;
        const sourceId = resolved.referenceSourceId;
        serializeCatalog(async () => {
          const inspected = await folderAccess.inspectFileReference(resolved.fileGrant!, resolved.fileIdentity);
          if (attempt !== referenceOpenSequence.current || epoch !== catalogEpochRef.current || catalogResetLock.current) return;
          await saveFileReferenceGrant(sourceId, inspected);
          if (attempt !== referenceOpenSequence.current || epoch !== catalogEpochRef.current || catalogResetLock.current) return;
          referenceGrantsRef.current = {...referenceGrantsRef.current, [sourceId]: inspected};
          setReferenceGrants(referenceGrantsRef.current);
          openPlayer({...resolved, fileGrant: inspected.grant}, positionMs, queue, queueIndex, queueMove, queueKind, true);
        }).catch(() => {
          if (attempt !== referenceOpenSequence.current || epoch !== catalogEpochRef.current || catalogResetLock.current) return;
          if (resolved.folderGrant && resolved.folderPath) {
            openPlayer({...resolved, fileGrant: undefined}, positionMs, queue, queueIndex, queueMove, queueKind, true);
          } else {
            Alert.alert('视频引用暂不可用', '原文件可能已被移动或删除。你可以从媒体库移除此条目，或保留记录后重新授权原文件。', [
              {text: '保留', style: 'cancel'},
              {text: '从媒体库移除', style: 'destructive', onPress: () => {
                if (epoch !== catalogEpochRef.current || catalogResetLock.current || !libraryRef.current.media.some(item => item.id === resolved.id)) return;
                removeDeadReferenceMedia(resolved.id, sourceId).catch(() => undefined);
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
    }
    const previous = libraryRef.current.history.find(row => row.mediaId === media.id);
    const resumable = previous && isContinuingPlayback(previous) ? previous : undefined;
    const validQueue = queue && queueIndex !== undefined &&
      queueIndex >= 0 && queueIndex < queue.length &&
      queue[queueIndex]?.id === media.id && queue.length > 1
      ? queue
      : undefined;
    const validQueueIndex = validQueue ? queueIndex : undefined;
    if (positionMs === undefined && resumable && reopenBehavior === 'ask' && !queueMove) {
      const alertEpoch = catalogEpochRef.current;
      const reopenWith = (targetPositionMs: number) => {
        if (alertEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
        const currentMedia = libraryRef.current.media.find(item => item.id === media.id);
        if (!currentMedia || currentMedia.available === false) return;
        const activeIds = new Set(libraryRef.current.media.filter(item => item.available !== false).map(item => item.id));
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
      resumable && (reopenBehavior === 'resume' || (queueMove && reopenBehavior === 'ask'))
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
    setPlaybackRequest({
      media,
      positionMs: startPositionMs,
      sessionId,
      ...(validQueue ? {queue: validQueue, queueIndex: validQueueIndex} : {}),
      ...(validQueue && queueKind ? {queueKind} : {}),
    });
    setPlayerPresentation(true);
  }

  useEffect(() => {
    let active = true;
    const revision = miniPreferenceRevision.current;
    loadMiniPlayerEnabled().then(enabled => {
      if (active && revision === miniPreferenceRevision.current) setMiniPlayerEnabled(enabled);
    }).catch(() => {
      if (active) setMiniPlayerIssue('迷你播放器偏好读取失败；本次默认开启。');
    }).finally(() => {if (active) setMiniPlayerReady(true);});
    return () => {active = false;};
  }, []);

  function leavePlayer() {
    referenceOpenSequence.current += 1;
    playerOpenRef.current = false;
    if (!miniPlayerReady || !miniPlayerEnabled || !activePlayerMedia) {closePlayer(); return;}
    checkpointPlaybackBeforeSwitch();
    setPlayerPresentation(false);
  }

  function changeMiniPlayerEnabled(enabled: boolean) {
    const revision = ++miniPreferenceRevision.current;
    setMiniPlayerEnabled(enabled);
    setMiniPlayerIssue('');
    if (!enabled && !playerOpenRef.current && activePlayerMedia) closePlayer();
    saveMiniPlayerEnabled(enabled).catch(() => {
      if (revision === miniPreferenceRevision.current) setMiniPlayerIssue('偏好保存失败；本次已生效，重启后可能恢复原设置。');
    });
  }

  function closePlayer() {
    referenceOpenSequence.current += 1;
    const latest = latestFrameRef.current;
    if (latest?.type !== 'ended' && latest?.mediaId && latest.durationMs && latest.positionMs !== undefined) {
      updateLibrary(
        checkpointPlayback(libraryRef.current, {
          mediaId: latest.mediaId,
          positionMs: latest.positionMs,
          durationMs: latest.durationMs,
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
  const tabTitle = tabs.find(item => item.id === tab)?.label ?? '首页';
  const homeModel = useMemo(() => buildHomeViewModel(availableLibraryMedia, library.history, metadataSnapshot.state.records, showContinue), [availableLibraryMedia, library.history, metadataSnapshot.state.records, showContinue]);
  const floatingPlayerVisible = Boolean(miniPlayerEnabled && activePlayerMedia && !playerOpen);
  const tabOccupiedInset = systemTabs ? (nativeTabInset || insets.bottom + 64) : Math.max(insets.bottom, 12) + tabBarHeight;
  const bottomOverlayInset = playerOpen ? 0 : tabOccupiedInset + (floatingPlayerVisible ? miniPlayerHeight + 10 : 0);
  const workEdgeEnabled = portraitPlayer && Boolean(selectedWork) && !playerOpen &&
    metadataTarget === null && !homeCustomizeVisible;
  const edgeIdentity = JSON.stringify([tab, selectedWork?.key ?? null, workEdgeEnabled]);
  const [edgeVisit, setEdgeVisit] = useState(() => ({identity: edgeIdentity, sequence: 1}));
  if (edgeVisit.identity !== edgeIdentity) {
    setEdgeVisit(prev => prev.identity === edgeIdentity ? prev : {identity: edgeIdentity, sequence: prev.sequence + 1});
  }
  const edgeToken = `work-visit-${edgeVisit.sequence}`;
  const edgeRoute = useRef({token: edgeToken, enabled: workEdgeEnabled, workKey: selectedWork?.key ?? null, lastGesture: 0});
  useLayoutEffect(() => {
    const prev = edgeRoute.current;
    edgeRoute.current = {
      token: edgeToken,
      enabled: workEdgeEnabled,
      workKey: selectedWork?.key ?? null,
      lastGesture: prev.token === edgeToken ? prev.lastGesture : 0,
    };
  }, [edgeToken, selectedWork?.key, workEdgeEnabled]);
  const returnFromWork = (expectedKey = selectedWorkKey) => setSelectedWorkKey(current => current === expectedKey ? null : current);
  const playerEdgeEnabled = portraitPlayer && playerOpen && Boolean(activePlayerMedia);
  // Keep the real source page rendered behind the opaque portrait player. It
  // remains inert until native completes the existing close action; no clone or
  // per-frame React state is involved in the interactive transition.
  const sourceHiddenForPlayer = playerOpen && !playerEdgeEnabled;
  // Reserve the destination mini-player before the interactive reveal begins.
  const exitBottomInset = tabOccupiedInset + (miniPlayerEnabled && activePlayerMedia ? miniPlayerHeight + 10 : 0);
  const sourceBottomInset = playerEdgeEnabled ? exitBottomInset : bottomOverlayInset;
  const rootInactive = Boolean(selectedWork) || playerOpen;
  // Detail may introduce its own mini-player, but must not relayout the root
  // scroll surface that will be revealed on back (including a bottom scroll).
  const rootSourceBottomInset = playerEdgeEnabled ? exitBottomInset : playerOpen ? 0 : bottomOverlayInset;
  const playerEdgeIdentity = JSON.stringify([playbackRequest?.sessionId ?? currentSessionIdRef.current, playerEdgeEnabled]);
  const [playerEdgeVisit, setPlayerEdgeVisit] = useState(() => ({identity: playerEdgeIdentity, sequence: 1}));
  if (playerEdgeVisit.identity !== playerEdgeIdentity) {
    setPlayerEdgeVisit(prev => prev.identity === playerEdgeIdentity ? prev : {identity: playerEdgeIdentity, sequence: prev.sequence + 1});
  }


  const catalogResetEligibility = useRef(false);
  catalogResetEligibility.current = !playerOpen && !activePlayerMedia && !folderBusy && !referencePickerBusy.current;
  async function clearCatalogRecords() {
    if (catalogResetRunning.current || !catalogResetEligibility.current) return;
    catalogResetRunning.current = true; catalogResetLock.current = true;
    setCatalogResetBusy(true); setCatalogResetMessage('正在清空媒体记录；视频文件不会删除…');
    catalogEpochRef.current += 1; folderOperationRef.current += 1; folderCancellationRef.current = null;
    setImportToast(null);
    queuedEventsRef.current = []; currentSessionIdRef.current = null; latestFrameRef.current = null;
    observedPlayingRef.current = null; setMiniPlaybackFrame(null); setMiniTransportRequest(null);
    setSelectedWorkKey(null); setMetadataTarget(null); setFolderScanProgress(null);
    try {
      await catalogMutationQueue.current.catch(() => undefined);
      await persistQueueRef.current.catch(() => undefined);
      await resetCatalogRecords();
      referenceGrantsRef.current = {}; setReferenceGrants({}); referenceStoreHealthy.current = true;
      const empty = emptyLibraryState(), folders = emptyFolderLibrary();
      libraryRef.current = empty; folderIndexRef.current = folders;
      setLibrary(empty); setFolderIndex(folders); setFolderIssue(''); setStorageIssue('');
      libraryReadyRef.current = true; setLibraryReady(true);
      catalogResetLock.current = false;
      setCatalogResetMessage('媒体库列表、文件与文件夹来源、目录字幕确认和播放记录已清空；所有视频文件与其他设置均保留。');
    } catch {
      setCatalogResetMessage('清空尚未完成；记录操作已暂停。请重试，不会删除视频文件。');
    } finally {catalogResetRunning.current = false; setCatalogResetBusy(false);}
  }
  function confirmCatalogReset() {
    if (catalogResetRunning.current || !catalogResetEligibility.current) return;
    const confirmedEpoch = catalogEpochRef.current;
    Alert.alert('清空媒体记录（保留视频）？',
      '不创建备份。将清空媒体库列表、单文件引用授权、文件夹来源与恢复副本、目录字幕确认及播放历史（并同步移除对应作品的本地 Bangumi 匹配记录，查询缓存与其余设置保留），不可撤销。Orvex 内已导入的视频及原始视频均不会删除。重新添加可能产生新记录，旧播放进度不会自动匹配。',
      [{text:'取消',style:'cancel'}, {text:'清空记录',style:'destructive',onPress:()=>{if (confirmedEpoch === catalogEpochRef.current) {clearCatalogRecords();}}}]);
  }

  // Align only the brand with home; preserve each page's content/grid insets.
  const brandInsetStyle = {marginLeft: Math.min(48, Math.max(16, width * 0.04)) - pageInset};
  const brandHeader = (
    <View testID="orvex-brand-wrapper" style={[styles.header, brandInsetStyle, tab === 'home' && !wide && styles.headerHome]}>
      <BrandHeading accent={accent} color={secondary} />
    </View>
  );

  return (
    <OrvexGlassSurfaceProvider
      dark={dark}
      reduceTransparency={reduceTransparency || systemReduceTransparency}
    >
    <ThumbnailVisibilityProvider>
    <View
      style={[styles.screen, { backgroundColor: theme.canvas }]}
    >
      <StatusBar barStyle={dark || (playerOpen && portraitPlayer) ? 'light-content' : 'dark-content'} />
      <View testID="tab-root-edge-backdrop" style={styles.tabRootLayer}
        nativeID="orvex-player-edge-backdrop" collapsable={false}
        pointerEvents={rootInactive ? 'none' : 'auto'}
        accessibilityElementsHidden={rootInactive}
        importantForAccessibility={rootInactive ? 'no-hide-descendants' : 'auto'}>
      <ThumbnailVisibilityViewport
        root={!(systemTabs && tab === 'settings')}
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
                ? Math.max(insets.top, 64)
                : !sourceHiddenForPlayer
                  ? Math.max(insets.top, 18) + 20
                : Math.max(insets.top, 18),
            paddingBottom: sourceHiddenForPlayer
              ? Math.max(insets.bottom, 28)
              : rootSourceBottomInset + 24,
            paddingHorizontal: pageInset,
          },
          systemTabs && tab === 'settings' ? styles.nativeSettingsContent : null,
        ]}
        showsVerticalScrollIndicator={false}
      >
        {!(systemTabs && tab === 'settings') ? <View style={[styles.pageHeading, styles.homePageHeading, styles.compactRootHeading, brandInsetStyle]}>
          <View testID={`${tab}-heading-copy`} style={styles.homePageHeadingCopy}>
            <BrandHeading pageTitle={tabTitle} titleTestID={`${tab}-page-title`} accent={accent} color={foreground} />
          </View>
          {tab === 'home' ? (
            <View style={styles.homeActions}>
              <HomeGlassButton
                iconOnly
                label="自定义首页"
                dark={dark}
                tintColor={secondary}
                onPress={() => setHomeCustomizeVisible(true)}
              />
            </View>
          ) : tab === 'library' && !sourceHiddenForPlayer ? (
            <View testID="library-import-menu" style={styles.homeActions}>
              <LibraryImportMenu dark={dark} tintColor={secondary}
                onImportVideo={() => {pickVideoReference();}} onImportFolder={addFolderRoot} />
            </View>
          ) : null}
        </View> : null}

        {tab === 'home' ? (
          <HomePage
            customizeVisible={homeCustomizeVisible}
            onCloseCustomize={() => setHomeCustomizeVisible(false)}
            viewModel={homeModel}
            dark={dark}
            foreground={foreground}
            secondary={secondary}
            accent={accent}
            wide={wide}
            recentCardWidth={recentCardWidth}
            recentGridGap={recentGridLayout.gap}
            onOpenPlayer={() => {pickVideoReference();}}
            onOpenLibrary={() => setTab('library')}
            onOpenHistory={() => setTab('history')}
            history={library.history}
            media={availableLibraryMedia}
            libraryReady={libraryReady}
            showContinue={showContinue}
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
            metadataRecords={metadataSnapshot.state.records}
            onOpenMetadata={items => openMetadata(items)}
            onOpenAnimeWork={workKey => {
              if (currentWorks.some(work => work.key === workKey)) setSelectedWorkKey(workKey);
            }}
            storageIssue={storageIssue}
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
            folderRoots={folderIndex.roots}
            folderEntries={joinedFolderEntries}
            folderBusy={folderBusy}
            folderScanProgress={folderScanProgress}
            folderIssue={folderIssue}
            onCancelFolderScan={cancelFolderScan}
            onScanFolderRoot={scanFolderRoot}
            onReauthorizeFolderRoot={reauthorizeFolderRoot}
            onRemoveFolderRoot={removeFolderRoot}
            media={availableLibraryMedia}
            works={currentWorks}
            history={library.history}
            onlyUnplayed={onlyUnplayed}
            onOnlyUnplayedChange={setOnlyUnplayed}
            compactLibrary={compactLibrary}
            onCompactLibraryChange={setCompactLibrary}
            workView={libraryWorkView}
            onWorkViewChange={setLibraryWorkView}
            onOpenWork={work => setSelectedWorkKey(work.key)}
            sortField={librarySort.field}
            sortDescending={librarySort.descending}
            onSortFieldChange={field => {
              if (field === librarySort.field) return;
              changeLibrarySort({field, descending: field === 'added'});
            }}
            onSortDirectionChange={() => changeLibrarySort({
              ...librarySort,
              descending: !librarySort.descending,
            })}
            onPlayMedia={(item, queue, queueIndex) => openPlayer(item, undefined, queue, queueIndex, false, queue ? 'folder-directory' : undefined)}
            libraryReady={libraryReady}
            onOpenMetadata={items => openMetadata(items)}
            metadataRecords={metadataSnapshot.state.records}
          />
        ) : tab === 'history' ? (
          <HistoryPage
            dark={dark}
            foreground={foreground}
            secondary={secondary}
            accent={accent}
            width={width}
            onOpenLibrary={() => setTab('library')}
            media={libraryMediaWithFolderGrants}
            history={library.history}
            onPlayMedia={(item, positionMs) => openPlayer(item, positionMs)}
            libraryReady={libraryReady}
          />
        ) : (
          <ErrorBoundary dark={dark} title="设置页面遇到问题" actionLabel="返回首页" onRecover={() => { setSettingsDepth(0); setTab('home'); }}>
            <SettingsPage
              nativeSettings={systemTabs}
              onDetailChange={setSettingsDepth}
              bottomInset={rootSourceBottomInset}
              detailBottomInset={floatingPlayerVisible ? bottomOverlayInset : 0}
              dark={dark}
              foreground={foreground}
              secondary={secondary}
              accent={accent}
              appearance={appearance}
              onAppearanceChange={changeAppearance}
              appearanceIssue={appearanceIssue}
              reduceTransparency={reduceTransparency}
              systemReduceTransparency={systemReduceTransparency}
              transparencyPreferenceIssue={transparencyPreferenceIssue}
              onReduceTransparencyChange={changeReduceTransparency}
              showContinue={showContinue}
              onShowContinueChange={changeShowContinue}
              onReopenBehaviorChange={changeReopenBehavior}
              onAutoNextChange={changeAutoNext}
              miniPlayerEnabled={miniPlayerEnabled} miniPlayerReady={miniPlayerReady} miniPlayerIssue={miniPlayerIssue} onMiniPlayerEnabledChange={changeMiniPlayerEnabled}
              onTouchGesturesChange={changeTouchGestures}
              homePreferenceIssue={homePreferenceIssue}
              metadataSnapshot={metadataSnapshot}
              metadataReady={metadataReady}
              metadataInitError={metadataInitError}
              onResetCatalog={confirmCatalogReset}
              resetCatalogDisabled={catalogResetBusy || playerOpen || Boolean(activePlayerMedia) || folderBusy}
              resetCatalogMessage={catalogResetMessage}
              onRetryMetadataInitialization={() => setMetadataInitAttempt(value => value + 1)}
              onAutomaticMetadataChange={enabled => metadataController.setAutomatic(enabled).catch(() => undefined)}
              onRetryMetadata={() => metadataController.retryFailed().catch(() => undefined)}
            />
          </ErrorBoundary>
        )}
      </ThumbnailVisibilityViewport>
      </View>

      {selectedWork ? (
        <OrvexEdgeBackView key={selectedWork.key} testID="work-detail-edge-host"
          nativeID="orvex-work-detail-surface" collapsable={false}
          style={[styles.workDetailOverlay, dark ? styles.workDetailOverlayDark : styles.workDetailOverlayLight,
            sourceHiddenForPlayer && styles.tabContentLayerHidden]}
          pointerEvents={playerOpen ? 'none' : 'auto'}
          accessibilityElementsHidden={playerOpen}
          importantForAccessibility={playerOpen ? 'no-hide-descendants' : 'auto'}
          enabled={workEdgeEnabled}
          edgeBackdropNativeId={workEdgeEnabled ? 'orvex-player-edge-backdrop' : undefined}
          routeToken={edgeToken} excludedBottomInset={bottomOverlayInset}
          onBack={event => {
            const route = edgeRoute.current;
            if (!route.enabled || !route.workKey || event.routeToken !== route.token ||
                !Number.isSafeInteger(event.gestureId) || event.gestureId <= route.lastGesture) return;
            route.lastGesture = event.gestureId;
            returnFromWork(route.workKey);
          }}>
          <ThumbnailVisibilityViewport scrollable
            style={styles.tabContentLayer}
            contentContainerStyle={[styles.content, {
              paddingTop: tab === 'home' && !sourceHiddenForPlayer
                ? wide ? Math.max(insets.top, 64) : Math.max(insets.top, 18) + 20
                : Math.max(insets.top, 18),
              paddingBottom: sourceHiddenForPlayer ? Math.max(insets.bottom, 28) : sourceBottomInset + 24,
              paddingHorizontal: pageInset,
            }]}
            showsVerticalScrollIndicator={false}>
            {brandHeader}
            <View style={styles.pageHeading}>
              <Pressable accessibilityRole="button" accessibilityLabel={playerOpen ? '返回作品列表' : '返回'}
                onPress={() => returnFromWork()} style={styles.backButton}>
                <Text style={[styles.backLabel, {color: accent}]}>‹ 返回</Text>
              </Pressable>
              <View>
                <Text accessibilityRole="header" style={[styles.title, {color: foreground}]}>{selectedWork.title}</Text>
                <Text style={[styles.subtitle, {color: secondary}]}>
                  {`${selectedWork.files.length} 个文件${selectedWork.seasons.length > 1 ? ` · ${selectedWork.seasons.length} 季` : selectedWork.seasons[0] > 1 ? ` · 第 ${selectedWork.seasons[0]} 季` : ''}${selectedWork.subject?.date ? ` · ${selectedWork.subject.date.slice(0, 4)}` : ''}`}
                </Text>
              </View>
            </View>
            <WorkDetailPage work={selectedWork} dark={dark} foreground={foreground} secondary={secondary} accent={accent}
              onPlayMedia={(item, queue) => openPlayer(item, undefined, queue, queue?.findIndex(row => row.id === item.id), false, queue ? 'collection' : undefined)}
              onOpenMetadata={items => openMetadata(items)} metadataRecords={metadataSnapshot.state.records} />
          </ThumbnailVisibilityViewport>
        </OrvexEdgeBackView>
      ) : null}

      {playerOpen || activePlayerMedia ? (
        // The player overlays the tab page; its thumbnails must not inherit
        // the hidden source page's tab-bar/mini-player clipping rectangle.
        <ThumbnailVisibilityProvider>
        <OrvexEdgeBackView
          testID="player-edge-back-host"
          enabled={playerEdgeEnabled}
          playerClose
          glassVisible={playerOpen}
          edgeBackdropNativeId={playerEdgeEnabled ? (selectedWork ? 'orvex-work-detail-surface' : 'orvex-player-edge-backdrop') : undefined}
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
            {!portraitPlayer ? <>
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
            </> : null}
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
                folderRoots={folderIndex.roots}
                folderEntries={joinedFolderEntries}
                mediaCatalog={libraryMediaWithFolderGrants}
                metadataRecords={metadataSnapshot.state.records}
                history={library.history}
                playerVisible={playerOpen}
                touchGestures={touchGestures}
                miniTransportRequest={miniTransportRequest}
                reduceTransparency={reduceTransparency || systemReduceTransparency}
                opaqueColor={dark ? '#151C28' : '#FFFFFF'}
                onQueueSelect={index => {
                  const request = playbackRequest;
                  if (!request?.queue) return;
                  if (index < 0 || index >= request.queue.length || index === request.queueIndex) return;
                  const currentQueue = request.queue.map(item => attachReferenceAccess(item, libraryRef.current,
                    folderIndexRef.current, referenceGrantsRef.current));
                  openPlayer(currentQueue[index], undefined, currentQueue, index, true, request.queueKind);
                }}
                onBrowseOpen={(item, queue, queueIndex, queueKind) =>
                  openPlayer(item, undefined, queue, queueIndex, true, queueKind)
                }
                onPlaybackEvent={event => {if (playbackCallbackEpoch === catalogEpochRef.current) handlePlaybackEventRef.current(event);}}
              />
            </ErrorBoundary>
          </ThumbnailVisibilityViewport>
        </OrvexEdgeBackView>
        </ThumbnailVisibilityProvider>
      ) : null}

      {systemTabs ? (
        <OrvexSystemTabs testID="native-bottom-tab-bar" style={styles.nativeTabsOverlay}
          items={tabs} selected={tab} hidden={playerOpen || (tab === 'settings' && settingsDepth > 0)} dark={dark} accent={accent}
          onBottomInset={setNativeTabInset}
          onSelect={id => { setSettingsDepth(0); setSelectedWorkKey(null); setTab(id as Tab); }} />
      ) : !playerOpen ? (
        <View
          testID="bottom-tab-bar"
          onLayout={event => setTabBarHeight(event.nativeEvent.layout.height)}
          style={[
            styles.tabBarPosition,
            {
              bottom: Math.max(insets.bottom, 12),
              width: Math.min(width - 32, wide ? 500 : 620),
            },
          ]}
        >
          <View style={[styles.tabBar, wide && styles.tabBarWide]}>
            <OrvexGlassSurface style={StyleSheet.absoluteFill} />
            {tabs.map(item => (
              <TabButton
                key={item.id}
                item={item}
                selected={tab === item.id}
                foreground={foreground}
                accent={accent}
                wide={wide}
                largeText={fontScale >= 1.5 && !wide}
                onPress={() => {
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
            {
              bottom: tabOccupiedInset + 10,
              width: Math.min(width - 32, wide ? 500 : 620),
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
      {importToast ? <ImportToast counts={importToast} bottom={Math.max(bottomOverlayInset, insets.bottom) + 8}
        foreground={foreground} secondary={secondary} onExpire={expireImportToast} /> : null}
      <ErrorBoundary dark={dark} title="资料面板遇到问题" actionLabel="关闭" onRecover={() => setMetadataTarget(null)}>
        <AnimeMetadataSheet
          visible={metadataTarget !== null}
          media={metadataTarget ?? []}
          records={metadataSnapshot.state.records}
          controller={metadataController}
          dark={dark}
          foreground={foreground}
          secondary={secondary}
          accent={accent}
          onClose={() => setMetadataTarget(null)}
        />
      </ErrorBoundary>
    </View>
    </ThumbnailVisibilityProvider>
    </OrvexGlassSurfaceProvider>
  );
}

function HeaderAction({symbolName, label, tintHex, onPress}: {symbolName: string; label: string; tintHex: string; onPress: () => void}) {
  return (
    <Pressable accessibilityRole="button" accessibilityLabel={label} onPress={onPress} style={styles.headerAction}>
      <OrvexGlassSurface style={StyleSheet.absoluteFill} />
      <OrvexSymbol
        accessibilityElementsHidden
        importantForAccessibility="no"
        symbolName={symbolName}
        pointSize={20}
        weight={2}
        tintHex={tintHex}
        style={styles.headerActionSymbol}
      />
    </Pressable>
  );
}

function MiniPlayerCard({
  media,
  dark,
  foreground,
  secondary,
  accent,
  sessionId,
  onExpand,
  onTogglePlayback,
  onClose,
}: {
  media: ImportedMedia;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  sessionId: string | null;
  onExpand: () => void;
  onTogglePlayback: () => void;
  onClose: () => void;
}) {
  const frame = useMiniPlaybackFrame(sessionId);
  const playing = frame?.isPlaying === true;
  const positionMs = Math.max(0, frame?.positionMs ?? 0);
  const durationMs = Math.max(0, frame?.durationMs ?? 0);
  const status = frame?.type === 'error'
    ? '暂不可播放'
    : frame?.type === 'ended'
      ? '已播放完毕'
      : frame === null
        ? '正在打开'
        : playing
          ? '正在播放'
          : '已暂停';
  const progress = durationMs > 0
    ? Math.min(1, Math.max(0, positionMs / durationMs))
    : 0;
  return (
    <GlassCard dark={dark} style={styles.miniPlayerCard} contentStyle={styles.miniPlayerContent}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={`展开播放器 ${animeDisplayTitle(media.name)}`}
        onPress={onExpand}
        style={styles.miniPlayerMain}
      >
        <View style={[styles.miniPlayerArtwork, {backgroundColor: getOrvexTheme(dark).artworkPlaceholder}]}>
          <OrvexSymbol
            accessibilityElementsHidden
            importantForAccessibility="no"
            symbolName="play.fill"
            pointSize={18}
            weight={2}
            tintHex={accent}
            style={styles.miniPlayerArtworkGlyph}
          />
          <OrvexThumbnail
            pointerEvents="none"
            mediaId={media.id}
            relativePath={media.relativePath}
            fileGrant={media.fileGrant} fileIdentity={media.fileIdentity} folderGrant={media.folderGrant}
            folderPath={media.folderPath}
            visible
            style={StyleSheet.absoluteFill}
          />
        </View>
        <View style={styles.miniPlayerCopy}>
          <Text numberOfLines={1} style={[styles.miniPlayerTitle, {color: foreground}]}>
            {animeDisplayTitle(media.name)}
          </Text>
          <Text testID="mini-player-status" numberOfLines={1} style={[styles.miniPlayerStatus, {color: secondary}]}>
            {status} · {formatTime(positionMs)}{durationMs > 0 ? ` / ${formatTime(durationMs)}` : ''}
          </Text>
          <View style={styles.miniPlayerProgressTrack}>
            <View style={[styles.miniPlayerProgressFill, {width: `${progress * 100}%`, backgroundColor: accent}]} />
          </View>
        </View>
      </Pressable>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={playing ? '暂停视频' : '继续播放'}
        accessibilityState={{disabled: frame === null || frame?.type === 'error'}}
        disabled={frame === null || frame?.type === 'error'}
        onPress={onTogglePlayback}
        style={styles.miniPlayerTransport}
      >
        <OrvexSymbol
          accessibilityElementsHidden
          importantForAccessibility="no"
          symbolName={playing ? 'pause.fill' : 'play.fill'}
          pointSize={20}
          weight={2}
          tintHex={accent}
          style={styles.miniPlayerTransportGlyph}
        />
      </Pressable>
      <Pressable accessibilityRole="button" accessibilityLabel="关闭迷你播放器" onPress={onClose} style={styles.miniPlayerTransport}>
        <OrvexSymbol accessibilityElementsHidden importantForAccessibility="no" symbolName="xmark" pointSize={18} weight={2} tintHex={secondary} style={styles.miniPlayerTransportGlyph} />
      </Pressable>
    </GlassCard>
  );
}

function LibraryPage({
  dark,
  foreground,
  secondary,
  accent,
  width,
  query,
  onQueryChange,
  media,
  works,
  history,
  onlyUnplayed,
  onOnlyUnplayedChange,
  compactLibrary,
  onCompactLibraryChange,
  workView,
  onWorkViewChange,
  onOpenWork,
  sortField,
  sortDescending,
  onSortFieldChange,
  onSortDirectionChange,
  onPlayMedia,
  libraryReady,
  onOpenMetadata,
  metadataRecords,
  folderRoots,
  folderEntries,
  folderBusy,
  folderScanProgress,
  folderIssue,
  onCancelFolderScan,
  onScanFolderRoot,
  onReauthorizeFolderRoot,
  onRemoveFolderRoot,
}: {
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  width: number;
  query: string;
  onQueryChange: (query: string) => void;
  media: ImportedMedia[];
  works: AnimeLibraryWork[];
  history: LibraryStateV1['history'];
  onlyUnplayed: boolean;
  onOnlyUnplayedChange: (value: boolean) => void;
  compactLibrary: boolean;
  onCompactLibraryChange: (value: boolean) => void;
  workView: boolean;
  onWorkViewChange: (value: boolean) => void;
  onOpenWork: (work: AnimeLibraryWork) => void;
  sortField: LibrarySortField;
  sortDescending: boolean;
  onSortFieldChange: (field: LibrarySortField) => void;
  onSortDirectionChange: () => void;
  onPlayMedia: (media: ImportedMedia, queue?: ImportedMedia[], queueIndex?: number) => void;
  libraryReady: boolean;
  onOpenMetadata: (media: ImportedMedia[]) => void;
  metadataRecords: Record<string, AnimeMetadataRecord>;
  folderRoots: FolderRootV1[];
  folderEntries: FolderEntryV1[];
  folderBusy: boolean;
  folderScanProgress: {rootId: string; folders: number; videos: number} | null;
  folderIssue: string;
  onCancelFolderScan: () => void;
  onScanFolderRoot: (root: FolderRootV1) => void;
  onReauthorizeFolderRoot: (root: FolderRootV1) => void;
  onRemoveFolderRoot?: (root: FolderRootV1) => void;
}) {
  const [browsingRootId, setBrowsingRootId] = useState<string | null>(null);
  const [browsingPath, setBrowsingPath] = useState('');
  const [librarySearchRowSize, setLibrarySearchRowSize] = useState(librarySearchMenuMinSize);
  const folderActionsRef = useRef({roots: folderRoots, busy: folderBusy, libraryReady, scan: onScanFolderRoot, reauthorize: onReauthorizeFolderRoot, remove: onRemoveFolderRoot});
  folderActionsRef.current = {roots: folderRoots, busy: folderBusy, libraryReady, scan: onScanFolderRoot, reauthorize: onReauthorizeFolderRoot, remove: onRemoveFolderRoot};
  const filteredMedia = sortLibraryMedia(
    filterAnimeLibraryMedia(media, history, query, onlyUnplayed, metadataRecords),
    sortField,
    sortDescending,
  );
  const matchingIds = new Set(filteredMedia.map(item => item.id));
  const filteredWorks = sortAnimeLibraryWorks(
    works.filter(work =>
      work.files.some(item => matchingIds.has(item.id)),
    ),
    sortField,
    sortDescending,
  );
  const resultCount = workView ? filteredWorks.length : filteredMedia.length;
  const availableWidth = Math.max(0, width - libraryPageInset(width) * 2);
  const columns = Math.max(2, Math.min(6, Math.floor(availableWidth / 174)));
  const itemWidth = (availableWidth - 16 * (columns - 1)) / columns;

  return (
    <View style={styles.pageBody}>
      <View testID="library-search-options-row" style={styles.librarySearchOptionsRow}>
        <View testID="library-search-field" style={[styles.searchField, styles.librarySearchGrow, styles.librarySearchField]}
          onLayout={event => {
            const height = event.nativeEvent.layout.height;
            if (Number.isFinite(height)) setLibrarySearchRowSize(Math.max(librarySearchMenuMinSize, height));
          }}>
          <OrvexGlassSurface style={StyleSheet.absoluteFill} />
          <OrvexSymbol
            accessibilityElementsHidden
            importantForAccessibility="no"
            symbolName="magnifyingglass"
            pointSize={22}
            weight={1}
            tintHex={secondary}
            style={styles.searchGlyph}
          />
          <TextInput
            accessibilityLabel="搜索作品或文件名"
            value={query}
            onChangeText={onQueryChange}
            placeholder="搜索作品或文件名"
            placeholderTextColor={secondary}
            returnKeyType="search"
            style={[styles.searchInput, styles.librarySearchInput, { color: foreground }]}
          />
          {query.length > 0 ? (
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="清空搜索"
              onPress={() => onQueryChange('')}
            >
              <Text style={[styles.clearSearch, { color: accent }]}>清除</Text>
            </Pressable>
          ) : null}
        </View>

        <LibraryOptionsMenu dark={dark} foreground={foreground} secondary={secondary} accent={accent} size={librarySearchRowSize}
          libraryReady={libraryReady} hasMedia={media.length > 0}
          workView={workView} onWorkViewChange={onWorkViewChange}
          onlyUnplayed={onlyUnplayed} onOnlyUnplayedChange={onOnlyUnplayedChange}
          compactLibrary={compactLibrary} onCompactLibraryChange={onCompactLibraryChange}
          sortField={sortField} onSortFieldChange={onSortFieldChange}
          sortDescending={sortDescending} onSortDirectionChange={onSortDirectionChange}
          folders={folderRoots.map((root, index) => {
            const rootEntries = folderEntries.filter(entry => entry.rootId === root.id);
            const duplicateName = folderRoots.filter(item => item.name === root.name).length > 1;
            const hintEntry = duplicateName
              ? (rootEntries.find(entry => entry.directory) ?? rootEntries[0])
              : undefined;
            const hint = duplicateName
              ? (hintEntry ? hintEntry.path.split('/')[0] : `#${index + 1}`)
              : '';
            return {
              id: root.id,
              name: hint ? `${root.name} · ${hint}` : root.name,
              count: rootEntries.filter(entry => !entry.directory).length,
              issue: root.issue,
              active: browsingRootId === root.id,
            };
          })}
          folderBusy={folderBusy}
          onBrowseFolder={(id: string) => {const current = folderActionsRef.current; if (!current.libraryReady || !current.roots.some(root => root.id === id)) return; setBrowsingRootId(id); setBrowsingPath('');}}
          onScanFolder={(id: string) => {const current = folderActionsRef.current; const root = current.roots.find(item => item.id === id); if (root && current.libraryReady && !current.busy) current.scan(root);}}
          onReauthorizeFolder={(id: string) => {const current = folderActionsRef.current; const root = current.roots.find(item => item.id === id); if (root && current.libraryReady && !current.busy) current.reauthorize(root);}}
          onRemoveFolder={(id: string) => {const current = folderActionsRef.current; const root = current.roots.find(item => item.id === id); if (root && current.libraryReady && !current.busy && current.remove) { if (browsingRootId === id) { setBrowsingRootId(null); setBrowsingPath(''); } current.remove(root); }}}
        />
      </View>
      {folderBusy && folderScanProgress ? (
        <View style={styles.folderProgressRow}>
          <Text style={[styles.settingLabel, styles.libraryStatusText, {color: secondary}]}>{`正在扫描 ${folderRoots.find(root => root.id === folderScanProgress.rootId)?.name ?? '文件夹'}：${folderScanProgress.folders} 个目录，发现 ${folderScanProgress.videos} 部视频`}</Text>
          <Pressable accessibilityRole="button" accessibilityLabel="取消文件夹扫描" onPress={onCancelFolderScan} style={styles.libraryFolderClose}>
            <Text style={[styles.folderActionText, {color: accent}]}>取消</Text>
          </Pressable>
        </View>
      ) : null}
      {folderIssue ? <Text accessibilityLiveRegion="polite" style={[styles.settingLabel, styles.folderIssueInline]}>{folderIssue}</Text> : null}
      {folderRoots.filter(root => root.issue).map(root => <Text key={root.id} accessibilityLiveRegion="polite" style={[styles.settingLabel, styles.folderIssueText]}>{`${root.name}：${root.issue}`}</Text>)}
      {folderRoots.filter(root => root.id === browsingRootId).map(root => {
        const rootEntries = folderEntries.filter(entry => entry.rootId === root.id);
        const siblingQueue = uniqueCanonicalQueue(rootEntries
          .filter(candidate => !candidate.directory && candidate.available &&
            candidate.path.split('/').slice(0, -1).join('/') === browsingPath)
          .sort((a, b) => naturalCompare(a.path.split('/').pop() ?? '', b.path.split('/').pop() ?? ''))
          .map(candidate => mediaForFolderEntry(media, candidate))
          .filter((item): item is ImportedMedia => item !== undefined));
        const siblingIndexById = new Map(siblingQueue.map((item, index) => [item.id, index]));
        return <View key={root.id} testID="library-active-folder-browser" style={[styles.folderLibraryPanel, dark ? styles.folderLibraryPanelDark : styles.folderLibraryPanelLight]}>
          <View style={styles.folderProgressRow}>
            <Text accessibilityRole="header" style={[styles.settingLabel, styles.libraryStatusText, {color: foreground}]}>{`${root.name} · ${rootEntries.filter(entry => !entry.directory).length} 部视频`}</Text>
            <Pressable accessibilityRole="button" accessibilityLabel="关闭文件夹浏览" onPress={() => {setBrowsingRootId(null); setBrowsingPath('');}} style={styles.libraryFolderClose}>
              <Text style={[styles.folderActionText, {color: accent}]}>关闭</Text>
            </Pressable>
          </View>
          <View style={styles.folderBrowser}>
            <View style={styles.folderBreadcrumbs}>
              <Pressable accessibilityRole="button" onPress={() => setBrowsingPath('')}>
                <Text style={[styles.folderBreadcrumbText, {color: accent}]}>{root.name}</Text>
              </Pressable>
              {browsingPath.split('/').filter(Boolean).map((part, index, parts) => {
                const path = parts.slice(0, index + 1).join('/');
                return <Pressable key={path} accessibilityRole="button" onPress={() => setBrowsingPath(path)}><Text style={[styles.folderBreadcrumbText, {color: accent}]}>{` / ${part}`}</Text></Pressable>;
              })}
            </View>
            {rootEntries
              .filter(entry => {
                const prefix = browsingPath ? `${browsingPath}/` : '';
                if (!entry.path.startsWith(prefix)) return false;
                return !entry.path.slice(prefix.length).includes('/');
              })
              .sort((a, b) => Number(b.directory) - Number(a.directory) || naturalCompare(a.path.split('/').pop() ?? '', b.path.split('/').pop() ?? ''))
              .map(entry => {
                const name = entry.path.split('/').pop() ?? entry.path;
                const video = !entry.directory;
                const rowMedia = mediaForFolderEntry(media, entry);
                const siblingIndex = siblingIndexById.get(entry.mediaId ?? entry.id) ?? -1;
                return (
                  <Pressable
                    key={entry.id}
                    accessibilityRole="button"
                    accessibilityLabel={video ? `播放 ${name}` : `打开文件夹 ${name}`}
                    disabled={video && (!entry.available || !rowMedia)}
                    onPress={() => video && rowMedia
                      ? onPlayMedia(rowMedia, siblingQueue.length > 1 ? siblingQueue : undefined, siblingIndex >= 0 ? siblingIndex : undefined)
                      : setBrowsingPath(browsingPath ? `${browsingPath}/${name}` : name)}
                    style={[styles.folderEntryRow, dark ? styles.folderEntryRowDark : styles.folderEntryRowLight]}
                  >
                    <Text style={[styles.settingLabel, {color: entry.available ? foreground : secondary}]}>{entry.directory ? '▸ ' : '▶ '}{name}</Text>
                    <Text style={[styles.settingLabel, {color: secondary}]}>{video ? (entry.available ? formatBytes(entry.size) : '不可用') : ''}</Text>
                  </Pressable>
                );
              })}
          </View>
        </View>;
      })}

      <SectionHeading
        title={query.trim() || onlyUnplayed ? '当前结果' : workView ? '全部作品' : '全部视频'}
        action={libraryReady ? `${resultCount} ${workView ? '项' : '部'}` : '读取中'}
        foreground={foreground}
        secondary={secondary}
      />

      {resultCount > 0 ? (
        workView ? (
          compactLibrary ? (
            <ThumbnailVisibilityViewport testID="library-work-list" style={styles.mediaList}>
              {filteredWorks.map(work => (
                <ThumbnailVisibilityItem key={work.key} itemKey={work.representative.id}>
                  {thumbnailVisible => (
                    <MediaRow
                      media={work.representative}
                      dark={dark}
                      compactCover
                      thumbnailVisible={thumbnailVisible}
                      foreground={foreground}
                      secondary={secondary}
                      actionLabel={work.episodeBased ? `打开作品 ${work.title}` : `播放 ${work.title}`}
                      titleOverride={work.title}
                      subtitle={work.episodeBased ? `${work.files.length} 集 · ${work.subject?.score?.toFixed(1) ? `${work.subject.score.toFixed(1)} 分 · ` : ''}最近添加 ${new Date(work.latestImportedAtMs).toLocaleDateString()}` : work.subject ? `Bangumi · ${work.subject.date || '日期未知'} · ${work.subject.score?.toFixed(1) ?? '评分未知'} · ${work.subject.platform || '类型未知'}` : `最近添加 ${new Date(work.latestImportedAtMs).toLocaleDateString()}`}
                      posterUri={allowedBangumiPosterUrl(work.subject?.posterUrl ?? null) ?? undefined}
                      defaultWorkCover={!work.subject} workCoverKey={work.key}
                      metadataActionLabel="番剧资料"
                      onMetadataPress={() => onOpenMetadata(work.subject ? work.files : [work.representative])}
                      onPress={() => work.episodeBased ? onOpenWork(work) : onPlayMedia(work.representative)}
                    />
                  )}
                </ThumbnailVisibilityItem>
              ))}
            </ThumbnailVisibilityViewport>
          ) : (
            <ThumbnailVisibilityViewport testID="library-work-grid" style={styles.libraryGrid}>
              {filteredWorks.map(work => {
                const item = work.representative;
                return (
                  <ThumbnailVisibilityItem
                    key={work.key}
                    style={{width: itemWidth}}
                    itemKey={item.id}
                  >
                    {thumbnailVisible => (
                      <View>
                        <Pressable
                          accessibilityRole="button"
                          accessibilityLabel={work.episodeBased ? `打开作品 ${work.title}` : `播放 ${item.name}`}
                          onPress={() => work.episodeBased ? onOpenWork(work) : onPlayMedia(item)}
                          style={styles.thumbnailItemPressable}
                        >
                          <MediaCover media={item} dark={dark} compact={false} poster posterWidth={itemWidth} showFilename={false} thumbnailVisible={thumbnailVisible} posterUri={allowedBangumiPosterUrl(work.subject?.posterUrl ?? null) ?? undefined} defaultWorkCover={!work.subject} workCoverKey={work.key} />
                          <Text numberOfLines={2} style={[styles.recentGridName, {color: foreground}]}>{work.title}</Text>
                          <Text style={[styles.recentGridDate, {color: secondary}]}>{work.subject ? `${work.subject.date?.slice(0, 4) || '年份未知'} · ${work.subject.score?.toFixed(1) ?? '评分未知'} · Bangumi` : work.episodeBased ? `${work.files.length} 集 · 未匹配` : '单文件 · 未匹配'}</Text>
                        </Pressable>
                        <Pressable accessibilityRole="button" accessibilityLabel={`查看 ${work.title} 番剧资料`} onPress={() => onOpenMetadata(work.subject ? work.files : [item])} style={styles.metadataGridAction}>
                          <Text style={[styles.metadataGridActionText, {color: accent}]}>番剧资料</Text>
                        </Pressable>
                      </View>
                    )}
                  </ThumbnailVisibilityItem>
                );
              })}
            </ThumbnailVisibilityViewport>
          )
        ) : compactLibrary ? (
          <ThumbnailVisibilityViewport testID="library-media-list" style={styles.mediaList}>
            {filteredMedia.map(item => {
              const subject = getConfirmedAnimeSubject(item, metadataRecords);
              return <ThumbnailVisibilityItem key={item.id} itemKey={item.id}>
              {thumbnailVisible => <MediaRow
                media={item}
                dark={dark}
                compactCover
                thumbnailVisible={thumbnailVisible}
                foreground={foreground}
                secondary={secondary}
                titleOverride={libraryFileTitle(item, subject)}
                subtitle={subject ? `Bangumi · ${subject.date || '日期未知'} · ${subject.score?.toFixed(1) ?? '评分未知'} · ${subject.platform || '类型未知'}` : `导入于 ${new Date(item.importedAtMs).toLocaleDateString()}`}
                metadataActionLabel="番剧资料"
                onMetadataPress={() => onOpenMetadata([item])}
                onPress={() => onPlayMedia(item)}
              />}
              </ThumbnailVisibilityItem>
            })}
          </ThumbnailVisibilityViewport>
        ) : (
          <ThumbnailVisibilityViewport testID="library-media-grid" style={styles.libraryGrid}>
            {filteredMedia.map(item => {
              const subject = getConfirmedAnimeSubject(item, metadataRecords);
              const title = libraryFileTitle(item, subject);
              return (
              <ThumbnailVisibilityItem
                key={item.id}
                style={{width: itemWidth}}
                itemKey={item.id}
              >
                {thumbnailVisible => (
                  <View>
                    <Pressable accessibilityRole="button" accessibilityLabel={`播放 ${item.name}`} onPress={() => onPlayMedia(item)} style={styles.thumbnailItemPressable}>
                      <MediaCover media={item} dark={dark} compact={false} poster posterWidth={itemWidth} showFilename={false} thumbnailVisible={thumbnailVisible} />
                      <Text numberOfLines={2} style={[styles.recentGridName, {color: foreground}]}>{title}</Text>
                      <Text numberOfLines={1} style={[styles.recentGridDate, {color: secondary}]}>{subject ? `Bangumi · ${subject.date?.slice(0, 4) || '年份未知'} · ${subject.score?.toFixed(1) ?? '评分未知'} · ${subject.platform || '动画'}` : localMediaCaption(item.name)}</Text>
                    </Pressable>
                    <Pressable accessibilityRole="button" accessibilityLabel={`查看 ${title} 番剧资料`} onPress={() => onOpenMetadata([item])} style={styles.metadataGridAction}>
                      <Text style={[styles.metadataGridActionText, {color: accent}]}>番剧资料</Text>
                    </Pressable>
                  </View>
                )}
              </ThumbnailVisibilityItem>
            );})}
          </ThumbnailVisibilityViewport>
        )
      ) : (
        <SurfaceCard dark={dark} contentStyle={styles.emptyCard}>
          <View style={styles.emptyIconLarge}>
            <OrvexSymbol
              accessibilityElementsHidden
              importantForAccessibility="no"
              symbolName={media.length > 0 && query.trim()
                ? 'magnifyingglass'
                : 'play.rectangle.on.rectangle'}
              pointSize={34}
              weight={1}
              tintHex="#91A0B9"
              style={styles.emptyGlyph}
            />
          </View>
          <Text style={[styles.cardTitle, styles.cardTitleCentered, { color: foreground }]}>
            {!libraryReady
              ? '正在读取媒体库…'
              : media.length === 0
                ? '媒体库，等你开场'
                : onlyUnplayed && query.trim()
                  ? '没有匹配的未播放视频'
                  : onlyUnplayed
                    ? '没有未播放视频'
                    : query.trim()
                      ? '没有找到视频'
                : '媒体库，等你开场'}
          </Text>
          <Text style={[styles.bodyText, styles.centerText, { color: secondary }]}>
            {media.length === 0
              ? '导入本地视频，建立自己的片库。'
              : onlyUnplayed && query.trim()
                ? '试试其他文件名关键词，或关闭“仅未播放”筛选。'
                : onlyUnplayed
                  ? '所有视频都有播放记录，可关闭“仅未播放”筛选查看。'
                  : query.trim()
                    ? '试试其他名称，或导入新的视频。'
                    : '导入本地视频，建立自己的片库。'}
          </Text>
          {media.length === 0 && libraryReady ? (
            <Text style={[styles.footnote, { color: secondary }]}>
              点右上角＋导入视频或文件夹。视频保留在原位置。
            </Text>
          ) : null}
        </SurfaceCard>
      )}
    </View>
  );
}

function WorkDetailPage({
  work,
  metadataRecords,
  dark,
  foreground,
  secondary,
  accent,
  onPlayMedia,
  onOpenMetadata,
}: {
  work: AnimeLibraryWork;
  metadataRecords: Record<string, AnimeMetadataRecord>;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  onPlayMedia: (media: ImportedMedia, queue?: ImportedMedia[]) => void;
  onOpenMetadata: (media: ImportedMedia[]) => void;
}) {
  const seasonFiles = new Map<number, ImportedMedia[]>();
  for (const item of work.files) {
    const season = parseAnimeFilename(item.name).season ?? 1;
    const items = seasonFiles.get(season) ?? [];
    items.push(item);
    seasonFiles.set(season, items);
  }
  const sections = work.episodeBased
    ? [...seasonFiles.entries()].sort(([left], [right]) => left - right)
    : [[0, work.files] as [number, ImportedMedia[]]];
  const confirmedQueue = work.origin === 'bangumi' && work.episodeBased && work.files.length > 1 ? work.files : undefined;
  return (
    <View testID="work-episode-detail" style={styles.pageBody}>
      {work.subject ? (
        <SurfaceCard dark={dark} contentStyle={[styles.cardContent, styles.metadataWorkSummary]}>
          <Text style={[styles.cardTitle, {color: foreground}]}>{work.subject.nameCn || work.subject.name}</Text>
          {work.subject.nameCn && work.subject.nameCn !== work.subject.name ? <Text style={[styles.bodyText, {color: secondary}]}>{work.subject.name}</Text> : null}
          <Text style={[styles.bodyText, {color: secondary}]}>资料来源：Bangumi · subject {work.subject.id}</Text>
          <Text style={[styles.bodyText, {color: secondary}]}>{[work.subject.platform, work.subject.date, work.subject.score !== null ? `${work.subject.score.toFixed(1)} 分` : '评分未知', work.subject.totalEpisodes ? `${work.subject.totalEpisodes} 集` : '集数未知'].filter(Boolean).join(' · ')}</Text>
        </SurfaceCard>
      ) : null}
      <SectionHeading title={work.episodeBased ? '分集' : '文件'} action={`${work.files.length} 个文件`} foreground={foreground} secondary={secondary} />
      {work.episodeBased && work.files.length > 0 ? (
        <View style={styles.workActionRow}>
          <PrimaryButton label="播放第一集" accent={accent} onPress={() => onPlayMedia(work.files[0], confirmedQueue)} />
        </View>
      ) : null}
      {work.origin === 'bangumi' ? <Pressable accessibilityRole="button" accessibilityLabel={`查看或更正 ${work.title} 番剧资料`} onPress={() => onOpenMetadata(work.files)} style={styles.workMetadataButton}>
        <OrvexGlassSurface style={StyleSheet.absoluteFill} />
        <Text style={[styles.workMetadataText, {color: foreground}]}>查看 / 更正 Bangumi 资料（作用于本组 {work.files.length} 个视频）</Text>
      </Pressable> : null}
      {sections.map(([season, items]) => (
      <View key={season}>
        {work.episodeBased && work.seasons.length > 1 ? <SectionHeading title={`第 ${season} 季`} action={`${items.length} 集`} foreground={foreground} secondary={secondary} /> : null}
        <ThumbnailVisibilityViewport testID="work-episode-list" style={styles.mediaList}>
        {items.map(item => {
          const parsed = parseAnimeFilename(item.name);
          const episode = parsed.episode === undefined ? '' : `第 ${parsed.episode} 集`;
          const linkedSubject = getConfirmedAnimeSubject(item, metadataRecords);
          return (
            <ThumbnailVisibilityItem key={item.id} itemKey={item.id}>
              {thumbnailVisible => (
                <MediaRow
                  media={item}
                  dark={dark}
                  compactCover
                  thumbnailVisible={thumbnailVisible}
                  foreground={foreground}
                  secondary={secondary}
                  subtitle={`${episode ? `${episode} · ` : ''}导入于 ${new Date(item.importedAtMs).toLocaleDateString()}`}
                  metaLine={linkedSubject ? `Bangumi · ${linkedSubject.date || '日期未知'} · ${linkedSubject.platform || '动画'}` : undefined}
                  titleOverride={linkedSubject ? `${linkedSubject.nameCn || linkedSubject.name}${episode ? ` · ${episode}` : ''}` : undefined}
                  posterUri={allowedBangumiPosterUrl(linkedSubject?.posterUrl ?? null) ?? undefined}
                  metadataActionLabel="番剧资料"
                  onMetadataPress={() => onOpenMetadata([item])}
                  onPress={() => onPlayMedia(item, confirmedQueue)}
                />
              )}
            </ThumbnailVisibilityItem>
          );
        })}
        </ThumbnailVisibilityViewport>
      </View>))}
    </View>
  );
}

function HistoryPage({
  dark,
  foreground,
  secondary,
  accent,
  width,
  onOpenLibrary,
  media,
  history,
  onPlayMedia,
  libraryReady,
}: {
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  width: number;
  onOpenLibrary: () => void;
  media: ImportedMedia[];
  history: LibraryStateV1['history'];
  onPlayMedia: (media: ImportedMedia, startPositionMs: number) => void;
  libraryReady: boolean;
}) {
  const horizontalInset = Math.min(48, Math.max(16, width * 0.04));
  const cardWidth = width - horizontalInset * 2;
  const historyCoverWidth = cardWidth < 320 ? 80 : 112;
  const rows = history.flatMap(record => {
    const item = media.find(candidate => candidate.id === record.mediaId);
    return item ? [{item, record}] : [];
  });

  return (
    <View style={styles.pageBody}>
      <SectionHeading
        title="最近播放"
        action={`${rows.length} 条记录`}
        foreground={foreground}
        secondary={secondary}
      />
      {rows.length > 0 ? (
        <ThumbnailVisibilityViewport style={styles.mediaList}>
          {rows.map(({item, record}) => {
            const canContinue = isContinuingPlayback(record);
            const startPositionMs = canContinue ? record.positionMs : 0;
            const actionLabel = canContinue ? '继续播放' : '从头播放';
            return (
              <ThumbnailVisibilityItem key={record.mediaId} itemKey={item.id}>
                {thumbnailVisible => (
                  <MediaRow
                    media={item}
                    dark={dark}
                    compactCover
                    historyCover
                    coverWidth={historyCoverWidth}
                    thumbnailVisible={thumbnailVisible}
                    foreground={foreground}
                    secondary={secondary}
                    subtitle={item.available === false
                      ? `文件夹不可用 · 已观看 ${formatTime(record.positionMs)} / ${formatTime(record.durationMs)}`
                      : `已观看 ${formatTime(record.positionMs)} / ${formatTime(record.durationMs)}`}
                    metaLine={`最近播放 ${formatHistoryTime(record.updatedAtMs)}`}
                    progressFraction={record.durationMs > 0 && Number.isFinite(record.positionMs) && Number.isFinite(record.durationMs)
                      ? Math.max(0, Math.min(1, record.positionMs / record.durationMs))
                      : undefined}
                    progressColor={accent}
                    trailingActionLabel={actionLabel}
                    onPress={() => onPlayMedia(item, startPositionMs)}
                    onTrailingPress={() => onPlayMedia(item, startPositionMs)}
                  />
                )}
              </ThumbnailVisibilityItem>
            );
          })}
        </ThumbnailVisibilityViewport>
      ) : (
        <SurfaceCard dark={dark} contentStyle={styles.emptyCard}>
          <View style={styles.emptyIconLarge}>
            <OrvexSymbol
              accessibilityElementsHidden
              importantForAccessibility="no"
              symbolName="clock.arrow.circlepath"
              pointSize={34}
              weight={1}
              tintHex="#91A0B9"
              style={styles.emptyGlyph}
            />
          </View>
          <Text style={[styles.cardTitle, styles.cardTitleCentered, {color: foreground}]}>
            {libraryReady ? '还没有播放记录' : '正在读取播放记录…'}
          </Text>
          <Text style={[styles.bodyText, styles.centerText, {color: secondary}]}>
            从媒体库播放视频后，可在这里查看进度并继续观看。
          </Text>
          <PrimaryButton label="前往媒体库" accent={accent} onPress={onOpenLibrary} />
        </SurfaceCard>
      )}
    </View>
  );
}

function MediaRow({
  media,
  dark = false,
  compactCover = false,
  historyCover = false,
  coverWidth,
  thumbnailVisible = false,
  foreground,
  secondary,
  subtitle,
  metaLine,
  titleOverride,
  actionLabel,
  progressFraction,
  progressColor,
  trailingActionLabel,
  onPress,
  onTrailingPress,
  metadataActionLabel,
  onMetadataPress,
  posterUri,
  defaultWorkCover = false,
  workCoverKey,
}: {
  media: ImportedMedia;
  dark?: boolean;
  compactCover?: boolean;
  historyCover?: boolean;
  coverWidth?: number;
  thumbnailVisible?: boolean;
  foreground: string;
  secondary: string;
  subtitle?: string;
  metaLine?: string;
  titleOverride?: string;
  actionLabel?: string;
  progressFraction?: number;
  progressColor?: string;
  trailingActionLabel?: string;
  onPress: () => void;
  onTrailingPress?: () => void;
  metadataActionLabel?: string;
  onMetadataPress?: () => void;
  posterUri?: string;
  defaultWorkCover?: boolean;
  workCoverKey?: string;
}) {
  return (
    <SurfaceCard dark={dark} style={styles.mediaRow}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={actionLabel ?? `播放 ${media.name}`}
        onPress={onPress}
        style={styles.mediaRowMain}
      >
        {compactCover ? (
          historyCover && coverWidth ? (
            <View style={[styles.historyPosterFrame, {width: coverWidth, height: coverWidth * 9 / 16}]}>
            <MediaCover media={media} dark={dark} compact landscapeWidth={coverWidth} thumbnailVisible={thumbnailVisible} posterUri={posterUri} />
              {progressFraction !== undefined && progressColor ? (
                <View
                  pointerEvents="none"
                  accessible
                  accessibilityRole="progressbar"
                  accessibilityLabel="播放进度"
                  accessibilityValue={{min: 0, max: 100, now: Math.round(progressFraction * 100)}}
                  style={styles.historyPosterProgressTrack}
                >
                  <View style={[styles.progressFill, {width: `${progressFraction * 100}%`, backgroundColor: progressColor}]} />
                </View>
              ) : null}
            </View>
          ) : (
            <MediaCover media={media} dark={dark} compact rowPoster thumbnailVisible={thumbnailVisible} posterUri={posterUri} defaultWorkCover={defaultWorkCover} workCoverKey={workCoverKey} />
          )
        ) : (
          <View style={styles.mediaRowIcon}>
            <OrvexSymbol
              accessibilityElementsHidden
              importantForAccessibility="no"
              symbolName="play.rectangle.on.rectangle"
              pointSize={34}
              weight={1}
              tintHex={foreground}
              style={styles.emptyGlyph}
            />
          </View>
        )}
        <View style={styles.mediaRowCopy}>
          <Text accessibilityLabel={media.name} numberOfLines={1} style={[styles.cardTitleSmall, {color: foreground}]}>
            {titleOverride ?? animeDisplayTitle(media.name)}
          </Text>
          <Text numberOfLines={1} style={[styles.bodyText, {color: secondary}]}>
            {subtitle ?? `导入于 ${new Date(media.importedAtMs).toLocaleDateString()}`}
          </Text>
          {metaLine ? (
            <Text numberOfLines={1} style={[styles.bodyText, {color: secondary}]}>
              {metaLine}
            </Text>
          ) : null}
          {!historyCover && progressFraction !== undefined && progressColor ? (
            <View
              accessibilityRole="progressbar"
              accessibilityLabel="播放进度"
              accessibilityValue={{min: 0, max: 100, now: Math.round(progressFraction * 100)}}
              style={styles.historyProgressTrack}
            >
              <View style={[styles.progressFill, {width: `${progressFraction * 100}%`, backgroundColor: progressColor}]} />
            </View>
          ) : null}
        </View>
        {!trailingActionLabel ? (
          <Text style={[styles.mediaRowAction, {color: foreground}]}>›</Text>
        ) : null}
      </Pressable>
      {trailingActionLabel && onTrailingPress ? (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={trailingActionLabel}
          accessibilityHint={`播放 ${media.name}`}
          onPress={onTrailingPress}
          style={styles.mediaRowPlaybackButton}
        >
          <OrvexGlassSurface style={StyleSheet.absoluteFill} />
          <OrvexSymbol
            accessibilityElementsHidden
            importantForAccessibility="no"
            symbolName="play.fill"
            pointSize={14}
            weight={2}
            tintHex={progressColor ?? foreground}
            style={styles.mediaRowPlaybackSymbol}
          />
          <Text
            numberOfLines={1}
            style={[
              styles.mediaRowPlaybackLabel,
              {color: progressColor ?? foreground},
            ]}
          >
            {trailingActionLabel}
          </Text>
        </Pressable>
      ) : null}
      {metadataActionLabel && onMetadataPress ? (
        <Pressable accessibilityRole="button" accessibilityLabel={metadataActionLabel} accessibilityHint="查看或更正 Bangumi 资料；按提示范围应用" onPress={onMetadataPress} style={styles.mediaRowPlaybackButton}>
          <OrvexGlassSurface style={StyleSheet.absoluteFill} />
          <Text style={[styles.mediaRowPlaybackLabel, {color: foreground}]}>{metadataActionLabel}</Text>
        </Pressable>
      ) : null}
    </SurfaceCard>
  );
}

function formatHistoryTime(timestampMs: number): string {
  if (!Number.isFinite(timestampMs)) return '最近播放时间未知';
  const date = new Date(timestampMs);
  if (!Number.isFinite(date.getTime())) return '最近播放时间未知';

  const now = new Date();
  const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  const yesterdayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1).getTime();
  const dateStart = new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime();
  const dayLabel = dateStart === todayStart
    ? '今天'
    : dateStart === yesterdayStart
      ? '昨天'
      : date.toLocaleDateString();
  const timeLabel = date.toLocaleTimeString(undefined, {hour: '2-digit', minute: '2-digit'});
  return `${dayLabel} ${timeLabel}`;
}

function formatBytes(bytes: number): string {
  if (bytes < 1024) return `${Math.floor(bytes)} B`;
  if (bytes < 1024 * 1024) return `${(bytes / 1024).toFixed(0)} KB`;
  return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
}

type OpenSourceLicenseEntry = {
  name: string;
  version?: string | null;
  license?: string | null;
  licenseFiles?: Array<{filename: string; text: string}>;
  source?: string;
  text?: string;
};

function SettingsPage({
  nativeSettings = false, onDetailChange, bottomInset = 0, detailBottomInset = 0,
  dark,
  foreground,
  secondary,
  accent,
  appearance,
  onAppearanceChange,
  appearanceIssue,
  reduceTransparency,
  systemReduceTransparency,
  transparencyPreferenceIssue,
  onReduceTransparencyChange,
  showContinue,
  onShowContinueChange,
  onReopenBehaviorChange,
  onAutoNextChange,
  onTouchGesturesChange,
  miniPlayerEnabled, miniPlayerReady, miniPlayerIssue, onMiniPlayerEnabledChange,
  homePreferenceIssue,
  metadataSnapshot,
  metadataReady,
  metadataInitError,
  onRetryMetadataInitialization,
  onAutomaticMetadataChange,
  onRetryMetadata,
  onResetCatalog, resetCatalogDisabled, resetCatalogMessage,
}: {
  nativeSettings?: boolean; onDetailChange: (depth: number) => void; bottomInset?: number; detailBottomInset?: number;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  appearance: Appearance;
  onAppearanceChange: (appearance: Appearance) => void;
  appearanceIssue: string;
  reduceTransparency: boolean;
  systemReduceTransparency: boolean;
  transparencyPreferenceIssue: string;
  onReduceTransparencyChange: (reduceTransparency: boolean) => void;
  showContinue: boolean;
  onShowContinueChange: (showContinue: boolean) => void;
  onReopenBehaviorChange: (behavior: ReopenBehavior) => void;
  onAutoNextChange: (enabled: boolean) => void;
  onTouchGesturesChange: (enabled: boolean) => void;
  miniPlayerEnabled: boolean; miniPlayerReady: boolean; miniPlayerIssue: string; onMiniPlayerEnabledChange: (enabled: boolean) => void;
  homePreferenceIssue: string;
  metadataSnapshot: MetadataControllerSnapshot;
  metadataReady: boolean;
  metadataInitError: string;
  onRetryMetadataInitialization: () => void;
  onAutomaticMetadataChange: (enabled: boolean) => void;
  onRetryMetadata: () => void;
  onResetCatalog: () => void; resetCatalogDisabled: boolean; resetCatalogMessage: string;
}) {
  const appearanceAnchor = useRef<React.ComponentRef<typeof View>>(null);
  const [licenseVisible, setLicenseVisible] = useState(false);
  const [selectedLicense, setSelectedLicense] = useState<OpenSourceLicenseEntry | null>(null);
  const licenseEntries: OpenSourceLicenseEntry[] = [
    ...(openSourceLicenses.podAcknowledgements ? [openSourceLicenses.podAcknowledgements] : []),
    ...openSourceLicenses.packages,
  ];
  const appearanceLabels: Record<Appearance, string> = {
    system: '跟随系统',
    light: '浅色',
    dark: '深色',
  };

  function chooseAppearance() {
    const modes: Appearance[] = ['system', 'light', 'dark'];
    const options = [
      ...modes.map(mode => `${mode === appearance ? '✓ ' : ''}${appearanceLabels[mode]}`),
      '取消',
    ];
    const anchor = findNodeHandle(appearanceAnchor.current);
    ActionSheetIOS.showActionSheetWithOptions(
      {
        title: '主题',
        options,
        cancelButtonIndex: options.length - 1,
        anchor: anchor ?? undefined,
        userInterfaceStyle: dark ? 'dark' : 'light',
        tintColor: accent,
      },
      index => {
        const selectedAppearance = modes[index];
        if (selectedAppearance !== undefined) onAppearanceChange(selectedAppearance);
      },
    );
  }

  return (
    <View style={nativeSettings ? styles.nativeSettingsPage : styles.pageBody}>
      {nativeSettings ? <NativeSettings dark={dark} accent={accent} appearance={appearance} appearanceIssue={appearanceIssue}
        reduceTransparency={reduceTransparency} systemReduceTransparency={systemReduceTransparency} transparencyPreferenceIssue={transparencyPreferenceIssue}
        showContinue={showContinue} homePreferenceIssue={homePreferenceIssue} metadataSnapshot={metadataSnapshot} metadataReady={metadataReady} metadataInitError={metadataInitError}
        resetCatalogDisabled={resetCatalogDisabled} resetCatalogMessage={resetCatalogMessage} licenseCount={licenseEntries.length} bottomInset={bottomInset} detailBottomInset={detailBottomInset}
        onAppearanceChange={onAppearanceChange} onReduceTransparencyChange={onReduceTransparencyChange} onShowContinueChange={onShowContinueChange}
        onReopenBehaviorChange={onReopenBehaviorChange} onAutoNextChange={onAutoNextChange} onTouchGesturesChange={onTouchGesturesChange}
          miniPlayerEnabled={miniPlayerEnabled} miniPlayerReady={miniPlayerReady} miniPlayerIssue={miniPlayerIssue} onMiniPlayerEnabledChange={onMiniPlayerEnabledChange}
        onAutomaticMetadataChange={onAutomaticMetadataChange} onRetryMetadataInitialization={onRetryMetadataInitialization} onRetryMetadata={onRetryMetadata}
        onResetCatalog={onResetCatalog} onLicense={() => {setSelectedLicense(null); setLicenseVisible(true);}} onDetailChange={onDetailChange} /> : <>

      <SettingsGroup title="外观" dark={dark} foreground={foreground}>
        <View ref={appearanceAnchor} collapsable={false}>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel={`主题，${appearanceLabels[appearance]}`}
            onPress={chooseAppearance}
            style={styles.settingRow}
          >
            <Text style={[styles.settingLabel, {color: foreground}]}>主题</Text>
            <Text style={[styles.preferenceSettingValue, {color: secondary}]}>
              {appearanceLabels[appearance]}  ›
            </Text>
          </Pressable>
        </View>
        <View style={styles.settingDivider} />
        <View style={styles.settingRow}>
          <View style={styles.settingCopy}>
            <Text style={[styles.settingLabel, { color: foreground }]}>减少透明效果</Text>
            <Text style={[styles.settingDetail, { color: secondary }]}>
              {transparencyPreferenceIssue || (systemReduceTransparency
                ? 'iOS 已启用此辅助功能，玻璃表面将改用不透明背景。'
                : '使用不透明背景替代系统玻璃表面。')}
            </Text>
          </View>
          <Switch
            accessibilityLabel="减少透明效果"
            accessibilityHint="使用不透明背景替代系统玻璃表面"
            value={reduceTransparency}
            onValueChange={onReduceTransparencyChange}
            trackColor={{ false: dark ? '#4B5565' : '#C7CDD5', true: accent }}
          />
        </View>
      </SettingsGroup>

      <SettingsGroup title="播放" dark={dark} foreground={foreground}>
        <PlaybackDefaultsSettings
          dark={dark}
          foreground={foreground}
          secondary={secondary}
          accent={accent}
          onReopenBehaviorChange={onReopenBehaviorChange}
          onAutoNextChange={onAutoNextChange}
          onTouchGesturesChange={onTouchGesturesChange}
          miniPlayerEnabled={miniPlayerEnabled} miniPlayerReady={miniPlayerReady} miniPlayerIssue={miniPlayerIssue} onMiniPlayerEnabledChange={onMiniPlayerEnabledChange}
        />
        <View style={styles.settingDivider} />
        <SettingRow
          title="外挂字幕"
          detail="播放页可选择外置字幕；样式与同步设置尚未迁移。"
          status="部分接入"
          foreground={foreground}
          secondary={secondary}
        />
      </SettingsGroup>

      <SettingsGroup title="首页" dark={dark} foreground={foreground}>
        <View style={styles.settingRow}>
          <View style={styles.settingCopy}>
            <Text style={[styles.settingLabel, { color: foreground }]}>显示继续观看</Text>
            <Text style={[styles.settingDetail, { color: secondary }]}>在首页显示可续播的视频。</Text>
          </View>
          <Switch
            accessibilityLabel="显示继续观看"
            accessibilityHint="控制首页续播内容的显示"
            value={showContinue}
            onValueChange={onShowContinueChange}
            trackColor={{ false: dark ? '#4B5565' : '#C7CDD5', true: accent }}
          />
        </View>
      </SettingsGroup>

      <SettingsGroup title="媒体记录" dark={dark} foreground={foreground}>
        <Pressable accessibilityRole="button" accessibilityLabel="清空媒体记录（保留视频）" accessibilityState={{disabled: resetCatalogDisabled}} disabled={resetCatalogDisabled} onPress={onResetCatalog} style={styles.settingRow}>
          <View style={styles.settingCopy}><Text style={[styles.settingLabel, {color: foreground}]}>清空媒体记录（保留视频）</Text><Text style={[styles.settingDetail, {color: secondary}]}>仅清空列表、来源和播放历史；不备份，不删除视频。请先关闭播放器并等待扫描结束。</Text></View>
        </Pressable>
        {resetCatalogMessage ? <Text accessibilityLiveRegion="polite" style={[styles.settingDetail, {color: secondary}]}>{resetCatalogMessage}</Text> : null}
      </SettingsGroup>

      <SettingsGroup title="资料匹配" dark={dark} foreground={foreground}>
        <MetadataSettingsControls snapshot={metadataSnapshot} ready={metadataReady} initializationError={metadataInitError} dark={dark} foreground={foreground} secondary={secondary} accent={accent} onAutomaticChange={onAutomaticMetadataChange} onRetry={onRetryMetadata} onRetryInitialization={onRetryMetadataInitialization} />
      </SettingsGroup>

      <SettingsGroup title="关于" dark={dark} foreground={foreground}>
        <SettingRow
          title="Orvex RN"
          detail="版本 1.0 · React Native 0.88.1 · MobileVLCKit 3.7.5"
          status=""
          foreground={foreground}
          secondary={secondary}
        />
        <View style={styles.settingDivider} />
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="开源许可"
          accessibilityHint={`查看 ${licenseEntries.length} 项第三方依赖许可`}
          onPress={() => {
            setSelectedLicense(null);
            setLicenseVisible(true);
          }}
          style={styles.settingRow}
        >
          <View style={styles.settingCopy}>
            <Text style={[styles.settingLabel, {color: foreground}]}>开源许可</Text>
            <Text style={[styles.settingDetail, {color: secondary}]}>
              查看随应用分发的第三方依赖许可（{licenseEntries.length} 项）
            </Text>
          </View>
          <Text style={[styles.settingLabel, {color: secondary}]}>›</Text>
        </Pressable>
      </SettingsGroup>
      </>}
      <Modal
        animationType="slide"
        presentationStyle="pageSheet"
        visible={licenseVisible}
        onRequestClose={() => selectedLicense ? setSelectedLicense(null) : setLicenseVisible(false)}
      >
        <View style={[styles.licenseModal, dark ? styles.licenseModalDark : styles.licenseModalLight]}>
          <OrvexGlassSurface style={StyleSheet.absoluteFill} />
          <View style={styles.licenseHeader}>
            {selectedLicense ? (
              <Pressable accessibilityRole="button" accessibilityLabel="返回许可列表" onPress={() => setSelectedLicense(null)} style={styles.licenseHeaderAction}>
                <Text style={[styles.licenseHeaderActionText, {color: accent}]}>‹ 返回</Text>
              </Pressable>
            ) : <View style={styles.licenseHeaderAction} />}
            <Text style={[styles.licenseHeaderTitle, {color: foreground}]} numberOfLines={1}>
              {selectedLicense ? selectedLicense.name : '开源许可'}
            </Text>
            <Pressable accessibilityRole="button" accessibilityLabel="关闭开源许可" onPress={() => setLicenseVisible(false)} style={styles.licenseHeaderAction}>
              <Text style={[styles.licenseHeaderActionText, {color: accent}]}>完成</Text>
            </Pressable>
          </View>
          {selectedLicense ? (
            <ScrollView contentContainerStyle={styles.licenseDetailContent}>
              <Text style={[styles.licenseMeta, {color: secondary}]}>
                {selectedLicense.version ? `版本 ${selectedLicense.version} · ` : ''}
                {selectedLicense.license ?? '许可标识未声明'}
              </Text>
              {selectedLicense.source ? (
                <Text style={[styles.licenseMeta, {color: secondary}]}>来源：{selectedLicense.source}</Text>
              ) : null}
              {selectedLicense.text ? (
                <Text selectable style={[styles.licenseText, {color: foreground}]}>{selectedLicense.text}</Text>
              ) : null}
              {(selectedLicense.licenseFiles ?? []).map(file => (
                <View key={file.filename} style={styles.licenseTextBlock}>
                  <Text style={[styles.licenseMeta, {color: secondary}]}>{file.filename}</Text>
                  <Text selectable style={[styles.licenseText, {color: foreground}]}>{file.text}</Text>
                </View>
              ))}
              {!selectedLicense.text && (selectedLicense.licenseFiles ?? []).length === 0 ? (
                <Text style={[styles.licenseMeta, {color: secondary}]}>未在已安装包中找到许可文本；以上仅显示包自身声明的许可元数据。</Text>
              ) : null}
            </ScrollView>
          ) : (
            <ScrollView contentContainerStyle={styles.licenseListContent}>
              <Text style={[styles.licenseIntro, {color: secondary}]}>以下信息来自 npm 锁定依赖与 iOS CocoaPods acknowledgements。许可标识按依赖元数据展示；未提供文本的项目会明确标注。</Text>
              {licenseEntries.map((entry, index) => (
                <React.Fragment key={`${entry.name}-${entry.version ?? ''}-${index}`}>
                  {index > 0 ? <View style={styles.settingDivider} /> : null}
                  <Pressable accessibilityRole="button" onPress={() => setSelectedLicense(entry)} style={styles.licenseRow}>
                    <View style={styles.settingCopy}>
                      <Text style={[styles.settingLabel, {color: foreground}]}>{entry.name}</Text>
                      <Text style={[styles.settingDetail, {color: secondary}]} numberOfLines={2}>
                        {entry.version ? `${entry.version} · ` : ''}{entry.license ?? '许可标识未声明'}
                        {entry.text || entry.licenseFiles?.length ? '' : ' · 无许可文本'}
                      </Text>
                    </View>
                    <Text style={[styles.settingLabel, {color: secondary}]}>›</Text>
                  </Pressable>
                </React.Fragment>
              ))}
            </ScrollView>
          )}
        </View>
      </Modal>
      {!nativeSettings ? <Text
        style={[styles.footnote, styles.appearanceNote, { color: secondary }]}
      >
        {homePreferenceIssue || appearanceIssue || '外观与首页偏好保存在本机；首页续播设置会在重启后恢复。'}
      </Text> : null}
    </View>
  );
}

function PlayerPage({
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
  onQueueSelect,
  onBrowseOpen,
  onPlaybackEvent,
}: {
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
  miniTransportRequest: {id: number; sessionId: string; playing: boolean} | null;
  request: {
    media: ImportedMedia;
    positionMs: number;
    sessionId: string;
    queue?: ImportedMedia[];
    queueIndex?: number;
    queueKind?: 'folder-directory' | 'collection';
  } | null;
  reduceTransparency: boolean;
  opaqueColor: string;
  onQueueSelect: (index: number) => void;
  onBrowseOpen: (media: ImportedMedia, queue?: ImportedMedia[], queueIndex?: number, queueKind?: 'folder-directory' | 'collection') => void;
  onPlaybackEvent: (event: PlaybackEvent) => void;
}) {
  const sharedPreferences = useSyncExternalStore(
    subscribePlayerPreferences,
    getPlayerPreferencesSnapshot,
    getPlayerPreferencesSnapshot,
  );
  const [activeSessionId, setActiveSessionId] = useState<string | null>(request?.sessionId ?? null);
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
  const [tracks, setTracks] = useState<{
    audio: {id: number; name: string}[];
    subtitles: {id: number; name: string}[];
    selectedAudio: number;
    selectedSubtitle: number;
    defaultAudio: number;
    defaultSubtitle: number;
    audioReady: boolean;
    subtitleReady: boolean;
    audioDefaultReady: boolean;
    subtitleDefaultReady: boolean;
  } | null>(null);
  const [controlCommand, setControlCommand] = useState('');
  const [controlStatus, setControlStatus] = useState('');
  const subtitleScanSequence = useRef(0);
  const subtitleScanContext = useRef({sessionId: request?.sessionId, generation: nativeGeneration, visible: playerVisible});
  subtitleScanContext.current = {sessionId: request?.sessionId, generation: nativeGeneration, visible: playerVisible};
  const [subtitleScanResult, setSubtitleScanResult] = useState<{sessionId: string; generation: string; value: string} | null>(null);
  const subtitleDirectoryContext = useRef({sessionId: request?.sessionId, generation: nativeGeneration, visible: playerVisible,
    media: request?.media, root: folderRoots.find(root => root.id === request?.media.folderRootId), records: metadataRecords});
  subtitleDirectoryContext.current = {sessionId: request?.sessionId, generation: nativeGeneration, visible: playerVisible,
    media: request?.media, root: folderRoots.find(root => root.id === request?.media.folderRootId), records: metadataRecords};
  const subtitleDirectoryController = useRef<SubtitleDirectoryController | null>(null);
  if (!subtitleDirectoryController.current) subtitleDirectoryController.current = new SubtitleDirectoryController(() => subtitleDirectoryContext.current);
  const directoryContextKey = subtitleDirectoryContextKey(subtitleDirectoryContext.current);
  const previousDirectoryContextKey = useRef(directoryContextKey);
  const [subtitleInvalidationPending, setSubtitleInvalidationPending] = useState(false);
  useEffect(() => onSubtitleDirectoryAuthorizationRevoked(rootId => {
    if (rootId && rootId !== subtitleDirectoryContext.current.root?.id) return;
    const hadContext = subtitleDirectoryController.current?.invalidate(); subtitleScanSequence.current += 1;
    setSubtitleScanResult(null); if (hadContext) setSubtitleInvalidationPending(true);
  }), []);
  useEffect(() => {
    if (previousDirectoryContextKey.current === directoryContextKey) return;
    previousDirectoryContextKey.current = directoryContextKey;
    const hadContext = subtitleDirectoryController.current?.invalidate(); subtitleScanSequence.current += 1;
    setSubtitleScanResult(null); if (hadContext) setSubtitleInvalidationPending(true);
  }, [directoryContextKey]);
  useEffect(() => () => {subtitleScanSequence.current += 1; subtitleDirectoryController.current?.invalidate();}, []);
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
    if (matches.length !== 1 || matches[0].files.length < 2) return undefined;
    const items = matches[0].files;
    return {items, index: items.findIndex(item => item.id === request.media.id), explicit: false};
  }, [request, mediaCatalog, metadataRecords]);

  const episodeQueueJson = useMemo(() => {
    if (!request || !landscapeEpisodeQueue || landscapeEpisodeQueue.items.length < 2) return '';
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
          episodeLabel: [parsed.season !== undefined ? `第 ${parsed.season} 季` : '',
            parsed.episode !== undefined ? `第 ${parsed.episode} 集` : ''].filter(Boolean).join(' · '),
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
    let active = true;
    loadPlayerPreferences()
      .then(saved => {
        if (!active) return;
        setCurrentRate(saved.rate);
        setCurrentFit(saved.fit);
      })
      .catch(() => setControlStatus('播放器偏好读取失败；使用默认速度和画面适配。'));
    return () => {
      active = false;
    };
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
    if (pendingCommand.current?.type === 'externalSubtitlePick' && type === 'subtitleTrack') setPendingCommand(null);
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
    try {payload = JSON.parse(raw);} catch {payload = {token: raw, smartEnabled: true};} // Legacy scan requests still face native smart/manual guards.
    if (!payload || typeof payload.token !== 'string' || !payload.token || payload.token.length > 128) return;
    const options: SubtitleScanOptions = {smartEnabled: payload.smartEnabled === true,
      explicitIntent: payload.explicitIntent === 'manual' || payload.explicitIntent === 'off' ? payload.explicitIntent : 'none'};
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
      pendingSheetSession.current = request?.sessionId ?? activeSessionId;
      setPendingPortraitSheet(target); setAdvancedControlsVisible(false);
    } else if (target === 'subtitles') setSubtitleSettingsVisible(true);
    else setQueueSheetVisible(true);
  }
  function finishAdvancedDismiss() {
    if (!presentationContext.current.visible || presentationContext.current.session !== (request?.sessionId ?? activeSessionId) || pendingSheetSession.current !== presentationContext.current.session) {setPendingPortraitSheet(null); return;}
    if (pendingPortraitSheet === 'subtitles') setSubtitleSettingsVisible(true);
    if (pendingPortraitSheet === 'queue') setQueueSheetVisible(true);
    setPendingPortraitSheet(null);
  }
  function closeChildSheet(target: 'subtitles' | 'queue') {
    if (portraitChrome) {pendingSheetSession.current = request?.sessionId ?? activeSessionId; setPendingPortraitSheet('advanced');}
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
        // The native return button carries a fresher VLC readback than the timer.
        // Only forward the current generation; empty/unknown/invalid frames fall
        // back to the last confirmed checkpoint in closePlayer().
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
    // Native overlay actions use the same serialized command/acknowledgement
    // path as RN settings, so preferences and stale-session guards stay intact.
    if (event.type === 'controlRequested') {
      if (event.sessionId !== activeSessionId || event.generation !== sessionGeneration.current) return;
      const type = event.controlType;
      const raw = event.controlValue ?? '';
      if (type === 'replay') {onPlaybackEvent(event);}
      else if (type === 'subtitleDirectoryScan' && event.generation) {scanSubtitleDirectory(raw, event.generation).catch(() => {});}
      else if (type === 'subtitleDirectoryInvalidate') {subtitleDirectoryController.current?.invalidate(); subtitleScanSequence.current += 1; setSubtitleScanResult(null);}
      else if (type === 'fit' && (raw === 'full' || raw === 'fill')) sendCommand(type, raw);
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
        const snapshot = JSON.parse(event.tracksJson) as {
          audio: {id: number; name: string}[];
          subtitles: {id: number; name: string}[];
          selectedAudio: number;
          selectedSubtitle: number;
          defaultAudio: number;
          defaultSubtitle: number;
          audioReady: boolean;
          subtitleReady: boolean;
          audioDefaultReady: boolean;
          subtitleDefaultReady: boolean;
        };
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
                  if (activeSessionId === pending.sessionId &&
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
        if ([0.5, 0.75, 1, 1.25, 1.5, 2].includes(applied)) {
          setCurrentRate(applied);
          if (pendingCommand.current?.type === 'rate' &&
              pendingCommand.current.id === event.controlRequestId) {
            persistApplied({rate: applied});
          } else {
            setControlStatus('VLC 已应用保存的速度');
          }
        }
      } else if (event.controlType === 'fit' && event.controlValue === 'full' ||
                 event.controlType === 'fit' && event.controlValue === 'fill') {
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
          style={[styles.player, { height: portraitChrome ? stageWidth * 9 / 16 : Math.max(220, (playerDetailWide ? screenWidth - 440 : screenWidth - 40) * 9 / 16) }]}
          portraitChrome={portraitChrome}
          portraitSettingsOpen={portraitChrome && (advancedControlsVisible || subtitleSettingsVisible || queueSheetVisible || pendingPortraitSheet !== null)}
          displayTitle={displayCurrent ? playerBrowserMediaTitle(displayCurrent, metadataRecords) : ''}
          sourcePath={request?.media.relativePath}
          sourceMediaId={request?.media.id}
          sourceFileGrant={request?.media.fileGrant}
          sourceFileIdentity={request?.media.fileIdentity}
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
      {portraitCurrent ? <View testID="portrait-current-media" style={[styles.portraitPlayerInset, styles.portraitCurrentMedia]}>
        <Text numberOfLines={2} accessibilityRole="header" style={[styles.cardTitleSmall, {color: foreground}]}>{playerBrowserMediaTitle(portraitCurrent, metadataRecords)}</Text>
        <Text testID="portrait-playback-state" style={[styles.bodyText, {color: secondary}]}>{portraitPlaying === null ? '准备播放' : portraitPlaying ? '正在播放' : '已暂停'}{portraitDuration > 0 ? ` · ${formatTime(portraitDuration)}` : ''}{currentEntryInfo && Number.isFinite(currentEntryInfo.size) && currentEntryInfo.size > 0 ? ` · ${formatBytes(currentEntryInfo.size)}` : ''}</Text>
      </View> : null}
      {activeSessionId ? (
        <View>
          {!portraitChrome ? <Pressable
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
          </Pressable> : null}
          <PlayerAdvancedContainer portrait={portraitChrome} visible={advancedControlsVisible} dark={dark} foreground={foreground} accent={accent} onClose={() => setAdvancedControlsVisible(false)} onDismiss={finishAdvancedDismiss}>
        <GlassCard dark={dark} contentStyle={styles.playerSettingsCard}>
          {request?.queue && request.queueIndex !== undefined ? (
            <View testID="playback-episode-queue" style={styles.playbackQueue}>
              <Text accessibilityLiveRegion="polite" style={[styles.settingLabel, {color: foreground}]}>
                {`第 ${parseAnimeFilename(request.media.name).episode ?? request.queueIndex + 1} 集 · ${request.queueIndex + 1} / ${request.queue.length}`}
              </Text>
              <View style={styles.playbackQueueButtons}>
                <QueueStepButton
                  label="上一集"
                  disabled={request.queueIndex <= 0}
                  foreground={foreground}
                  accent={accent}
                  onPress={() => onQueueSelect(request.queueIndex! - 1)}
                />
                <QueueStepButton
                  label="下一集"
                  disabled={request.queueIndex >= request.queue.length - 1}
                  foreground={foreground}
                  accent={accent}
                  onPress={() => onQueueSelect(request.queueIndex! + 1)}
                />
                <QueueStepButton
                  label="选集"
                  disabled={false}
                  foreground={foreground}
                  accent={accent}
                  onPress={() => openChildSheet('queue')}
                />
              </View>
            </View>
          ) : null}
          <Text style={[styles.sectionTitle, {color: foreground}]}>播放控制</Text>
          <Text style={[styles.settingLabel, {color: secondary}]}>播放速度</Text>
          <View style={styles.playerOptionRow}>
            {([0.5, 0.75, 1, 1.25, 1.5, 2] as PlaybackRate[]).map(rate => (
              <PlayerOption
                key={rate}
                label={`${rate}×`}
                selected={currentRate === rate}
                disabled={!nativeGeneration}
                foreground={foreground}
                accent={accent}
                onPress={() => sendCommand('rate', rate)}
              />
            ))}
          </View>
          <Text style={[styles.settingLabel, {color: secondary}]}>画面适配</Text>
          <View style={styles.playerOptionRow}>
            {([
              {value: 'full', label: '完整显示'},
              {value: 'fill', label: '填满画面'},
            ] as {value: VideoFit; label: string}[]).map(option => (
              <PlayerOption
                key={option.value}
                label={option.label}
                selected={currentFit === option.value}
                disabled={!nativeGeneration}
                foreground={foreground}
                accent={accent}
                onPress={() => sendCommand('fit', option.value)}
              />
            ))}
          </View>
          <Text style={[styles.settingLabel, {color: secondary}]}>
            {outputVolumeType === 'systemVolume' ? '系统音量' : '音量'}{outputVolume === null ? '（读取中…）' : `（${Math.round(outputVolume)}%）`}
          </Text>
          <Slider
            testID="player-volume-slider"
            accessibilityLabel={outputVolumeType === 'systemVolume' ? '系统音量' : '音量'}
            accessibilityValue={outputVolume === null ? undefined : {min: 0, max: 100, now: Math.round(outputVolume), text: `${Math.round(outputVolume)}%`}}
            minimumValue={0}
            maximumValue={100}
            step={1}
            value={outputVolume ?? 100}
            disabled={!nativeGeneration || outputVolume === null}
            minimumTrackTintColor={accent}
            maximumTrackTintColor={dark ? '#455065' : '#CBD3DF'}
            thumbTintColor={accent}
            onValueChange={value => {
              setOutputVolume(value);
              if (outputVolumeType) queueDisplayLevelPreview(outputVolumeType, Math.round(value));
            }}
            onSlidingComplete={value => {
              setOutputVolume(value);
              if (outputVolumeType) queueDisplayLevelPreview(outputVolumeType, Math.round(value));
            }}
            style={styles.playerLevelSlider}
          />
          <Text style={[styles.settingLabel, {color: secondary}]}>
            亮度{displayBrightness === null ? '（请使用系统控制）' : `（${Math.round(displayBrightness)}%）`}
          </Text>
          {displayBrightness === null ? (
            <Text style={[styles.settingDetail, {color: secondary}]}>当前设备不提供应用内屏幕亮度调节。</Text>
          ) : (
            <Slider
              testID="player-brightness-slider"
              accessibilityLabel="亮度"
              accessibilityValue={{min: 5, max: 100, now: Math.round(displayBrightness), text: `${Math.round(displayBrightness)}%`}}
              minimumValue={5}
              maximumValue={100}
              step={1}
              value={displayBrightness}
              disabled={!nativeGeneration}
              minimumTrackTintColor={accent}
              maximumTrackTintColor={dark ? '#455065' : '#CBD3DF'}
              thumbTintColor={accent}
              onValueChange={value => {
                setDisplayBrightness(value);
                queueDisplayLevelPreview('brightness', Math.round(value));
              }}
              onSlidingComplete={value => {
                setDisplayBrightness(value);
                queueDisplayLevelPreview('brightness', Math.round(value));
              }}
              style={styles.playerLevelSlider}
            />
          )}
          <Text style={[styles.settingLabel, {color: secondary}]}>内嵌音轨</Text>
          <View style={styles.playerOptionRow}>
            <PlayerOption
              label="关闭音轨"
              selected={tracks?.selectedAudio === -1}
              disabled={!nativeGeneration}
              foreground={foreground}
              accent={accent}
              onPress={() => sendCommand('audioTrack', -1)}
            />
            <PlayerOption
              label="自动选择（VLC 默认音轨）"
              selected={Boolean(tracks?.audioDefaultReady && tracks.defaultAudio >= 0 && tracks.selectedAudio === tracks.defaultAudio)}
              disabled={!nativeGeneration || !tracks?.audioReady || !tracks.audioDefaultReady || tracks.defaultAudio < 0}
              hint={tracks?.audioDefaultReady && tracks.defaultAudio < 0 ? 'VLC 当前没有可恢复的默认音轨' : '正在读取 VLC 默认音轨'}
              foreground={foreground}
              accent={accent}
              onPress={() => sendCommand('audioAuto', 0)}
            />
            {tracks?.audio.map(track => (
              <PlayerOption
                key={track.id}
                label={track.name}
                selected={tracks.selectedAudio === track.id}
                disabled={!nativeGeneration}
                foreground={foreground}
                accent={accent}
                onPress={() => sendCommand('audioTrack', track.id)}
              />
            ))}
            {tracks && !tracks.audioReady ? <Text style={[styles.bodyText, {color: secondary}]}>正在读取音轨…</Text> : null}
            {tracks?.audioReady && tracks.audio.length === 0 ? <Text style={[styles.bodyText, {color: secondary}]}>没有可用音轨</Text> : null}
          </View>
          <Text style={[styles.settingLabel, {color: secondary}]}>字幕轨道（内嵌与外置）</Text>
          <Text style={[styles.bodyText, {color: secondary}]}>支持 SRT、ASS、SSA 和 WebVTT；外置字幕仅用于当前播放会话。</Text>
          <View style={styles.playerOptionRow}>
            <PlayerOption
              label="选择外置字幕"
              selected={false}
              disabled={!nativeGeneration}
              foreground={foreground}
              accent={accent}
              onPress={() => sendCommand('externalSubtitlePick', '')}
            />
            <PlayerOption
              label="关闭字幕"
              selected={tracks?.selectedSubtitle === -1}
              disabled={!nativeGeneration}
              foreground={foreground}
              accent={accent}
              onPress={() => sendCommand('subtitleTrack', -1)}
            />
            <PlayerOption
              label="自动选择（VLC 默认字幕）"
              selected={Boolean(tracks?.subtitleDefaultReady && tracks.defaultSubtitle >= 0 && tracks.selectedSubtitle === tracks.defaultSubtitle)}
              disabled={!nativeGeneration || !tracks?.subtitleReady || !tracks.subtitleDefaultReady || tracks.defaultSubtitle < 0}
              hint={tracks?.subtitleDefaultReady && tracks.defaultSubtitle < 0 ? 'VLC 当前没有可恢复的默认字幕轨道' : '正在读取 VLC 默认字幕'}
              foreground={foreground}
              accent={accent}
              onPress={() => sendCommand('subtitleAuto', 0)}
            />
            {tracks?.subtitles.map(track => (
              <PlayerOption
                key={track.id}
                label={track.name}
                selected={tracks.selectedSubtitle === track.id}
                disabled={!nativeGeneration}
                foreground={foreground}
                accent={accent}
                onPress={() => sendCommand('subtitleTrack', track.id)}
              />
            ))}
            <PlayerOption
              label="字幕设置…"
              selected={false}
              disabled={!nativeGeneration}
              foreground={foreground}
              accent={accent}
              onPress={() => openChildSheet('subtitles')}
            />
            {tracks && !tracks.subtitleReady ? <Text style={[styles.bodyText, {color: secondary}]}>正在读取字幕…</Text> : null}
            {tracks?.subtitleReady && tracks.subtitles.length === 0 ? <Text style={[styles.bodyText, {color: secondary}]}>没有可用字幕</Text> : null}
          </View>
          <Text testID="player-control-status" accessibilityLiveRegion="polite" style={[styles.bodyText, {color: secondary}]}>
            {controlStatus || (tracks ? '轨道列表来自当前 VLC 会话。' : '正在读取当前会话的音轨与字幕…')}
          </Text>
        </GlassCard>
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
      <Modal
        animationType="slide"
        presentationStyle="pageSheet"
        testID="player-subtitle-modal"
        visible={subtitleSettingsVisible}
        onRequestClose={() => closeChildSheet('subtitles')}
        onDismiss={finishChildDismiss}
      >
        <View style={[styles.licenseModal, dark ? styles.licenseModalDark : styles.licenseModalLight]}>
          <OrvexGlassSurface style={StyleSheet.absoluteFill} />
          <View style={styles.licenseHeader}>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="关闭字幕设置"
              onPress={() => closeChildSheet('subtitles')}
              style={styles.licenseHeaderAction}
            >
              <Text style={[styles.licenseHeaderActionText, {color: accent}]}>完成</Text>
            </Pressable>
            <Text style={[styles.licenseHeaderTitle, {color: foreground}]}>字幕设置</Text>
            <View style={styles.licenseHeaderAction} />
          </View>
          <ScrollView contentContainerStyle={styles.subtitleDelaySheetContent}>
            <Text style={[styles.sectionTitle, {color: foreground}]}>同步延迟</Text>
            <Text style={[styles.bodyText, {color: secondary}]}>正值让字幕较晚显示，负值让字幕较早显示。拖动后松开以应用。</Text>
            <Text accessibilityLiveRegion="polite" style={[styles.subtitleDelayValue, {color: foreground}]}>
              {subtitleDelayDraftSeconds > 0
                ? `字幕较晚 ${subtitleDelayDraftSeconds.toFixed(1)} 秒`
                : subtitleDelayDraftSeconds < 0
                  ? `字幕较早 ${Math.abs(subtitleDelayDraftSeconds).toFixed(1)} 秒`
                  : '同步（0.0 秒）'}
            </Text>
            <Slider
              testID="subtitle-delay-slider"
              accessibilityLabel="字幕同步延迟"
              accessibilityValue={{
                min: -10,
                max: 10,
                now: subtitleDelayDraftSeconds,
                text: `${subtitleDelayDraftSeconds.toFixed(1)} 秒`,
              }}
              minimumValue={-10}
              maximumValue={10}
              step={0.1}
              value={subtitleDelayDraftSeconds}
              minimumTrackTintColor={accent}
              maximumTrackTintColor={dark ? '#596273' : '#C4CBD4'}
              thumbTintColor={accent}
              disabled={!subtitlePreferenceReady || !tracks?.subtitleReady || Boolean(pendingCommandType)}
              onValueChange={value => setSubtitleDelayDraftSeconds(normalizeSubtitleDelaySeconds(value))}
              onSlidingComplete={submitSubtitleDelay}
              style={styles.subtitleDelaySlider}
            />
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="重置字幕延迟为 0 秒"
              accessibilityState={{disabled: !subtitlePreferenceReady || !tracks?.subtitleReady || Boolean(pendingCommandType)}}
              disabled={!subtitlePreferenceReady || !tracks?.subtitleReady || Boolean(pendingCommandType)}
              onPress={() => submitSubtitleDelay(0)}
              style={[styles.subtitleDelayReset, {borderColor: `${accent}70`}]}
            >
              <Text style={[styles.subtitleDelayResetText, {color: accent}]}>重置为 0 秒</Text>
            </Pressable>
            <Text accessibilityLiveRegion="polite" style={[styles.bodyText, {color: secondary}]}>
              {pendingCommandType === 'subtitleDelay' ? '正在等待 VLC 确认…' : controlStatus}
            </Text>
          </ScrollView>
        </View>
      </Modal>
    </View>
  );
}

function PlayerAdvancedContainer({portrait, visible, dark, foreground, accent, onClose, onDismiss, children}: {
  portrait: boolean; visible: boolean; dark: boolean; foreground: string; accent: string;
  onClose: () => void; onDismiss: () => void; children: React.ReactNode;
}) {
  const insets = useSafeAreaInsets();
  const controls = <View testID="player-advanced-controls" style={!visible && styles.playerAdvancedHidden} accessibilityElementsHidden={!visible} importantForAccessibility={visible ? 'auto' : 'no-hide-descendants'}>{children}</View>;
  return <>{!portrait ? controls : null}<Modal testID="portrait-settings-modal" visible={portrait && visible} animationType="slide" presentationStyle="pageSheet" onRequestClose={onClose} onDismiss={onDismiss}>
    <View style={[styles.portraitSettingsSheet, dark ? styles.portraitSheetDark : styles.portraitSheetLight, {paddingTop: Math.max(16, insets.top), paddingBottom: Math.max(16, insets.bottom)}]}>
      <View style={styles.playerFolderHeader}><Text accessibilityRole="header" style={[styles.cardTitleSmall, {color: foreground}]}>播放设置</Text><Pressable accessibilityRole="button" accessibilityLabel="关闭播放设置" onPress={onClose} style={styles.backButton}><Text style={{color: accent}}>完成</Text></Pressable></View>
      <ScrollView>{portrait ? controls : null}</ScrollView>
    </View>
  </Modal></>;
}

function PlayerFolderBrowser({
  portraitChrome = false,
  playing = false,
  projectionDuration = 0,
  request,
  roots,
  entries,
  mediaCatalog,
  metadataRecords,
  history,
  screenWidth,
  dark,
  foreground,
  secondary,
  accent,
  onQueueSelect,
  onBrowseOpen,
}: {
  portraitChrome?: boolean;
  playing?: boolean | null;
  projectionDuration?: number;
  request: {
    media: ImportedMedia;
    sessionId: string;
    queue?: ImportedMedia[];
    queueIndex?: number;
    queueKind?: 'folder-directory' | 'collection';
  };
  roots: FolderRootV1[];
  entries: FolderEntryV1[];
  mediaCatalog: ImportedMedia[];
  metadataRecords: Record<string, AnimeMetadataRecord>;
  history: LibraryStateV1['history'];
  screenWidth: number;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  onQueueSelect: (index: number) => void;
  onBrowseOpen: (media: ImportedMedia, queue?: ImportedMedia[], queueIndex?: number, queueKind?: 'folder-directory' | 'collection') => void;
}) {
  const currentEntry = entries.find(entry => entry.rootId === request.media.folderRootId && (entry.mediaId ?? entry.id) === request.media.id && !entry.directory);
  const [rootId, setRootId] = useState<string | null>(
    request.media.sourceKind === 'folder' ? request.media.folderRootId ?? currentEntry?.rootId ?? null : null,
  );
  const [path, setPath] = useState(() => {
    const entryPath = currentEntry?.path ?? request.media.folderPath;
    const slash = entryPath?.lastIndexOf('/') ?? -1;
    return slash < 0 ? '' : entryPath!.slice(0, slash);
  });
  const currentWork = buildAnimeLibraryWorks(mediaCatalog, metadataRecords)
    .find(work => work.files.some(item => item.id === request.media.id));
  const collectionItems = request.queueKind === 'collection' && request.queue
    ? request.queue
    : currentWork?.files.length && currentWork.files.length > 1
      ? currentWork.files
      : undefined;
  const [mode, setMode] = useState<'folder' | 'collection'>(collectionItems ? 'collection' : 'folder');
  const [query, setQuery] = useState('');
  const [onlyUnplayed, setOnlyUnplayed] = useState(false);
  const matches = createPlayerBrowserPredicate(history, query, onlyUnplayed, metadataRecords);
  const filtering = query.trim().length > 0 || onlyUnplayed;
  function navigate(nextRootId: string | null, nextPath: string) {
    setRootId(nextRootId); setPath(nextPath); setQuery('');
  }
  const sideBySide = screenWidth >= 1000;
  const root = roots.find(item => item.id === rootId);
  const canToggleCollection = (collectionItems?.length ?? 0) > 1;
  const browsingCollection = canToggleCollection && mode === 'collection';
  const collectionCurrentIndex = collectionItems?.findIndex(item => item.id === request.media.id) ?? -1;
  const collectionMatchesSession = browsingCollection && request.queueKind === 'collection' &&
    request.queue?.length === collectionItems?.length &&
    request.queue?.every((item, index) => item.id === collectionItems?.[index]?.id);
  const prefix = path.length > 0 ? `${path}/` : '';
  const directoryChildren = rootId === null ? [] : entries
    .filter(entry => entry.rootId === rootId && entry.path.startsWith(prefix) && !entry.path.slice(prefix.length).includes('/'))
    .sort((a, b) => Number(b.directory) - Number(a.directory) || naturalCompare(a.path.split('/').pop() ?? '', b.path.split('/').pop() ?? ''));
  const importedRows = mediaCatalog.filter(item => item.sourceKind !== 'folder' && item.available !== false && matches(item));
  const collection = collectionItems ?? [];
  const visibleDirectoryChildren = directoryChildren.filter(entry => entry.directory || matches(
    mediaForFolderEntry(mediaCatalog, entry) ??
    {id: entry.id, name: entry.path.split('/').pop() ?? entry.path, relativePath: '', importedAtMs: 0},
  ));
  const visibleVideoCount = browsingCollection ? collection.filter(matches).length
    : root ? visibleDirectoryChildren.filter(entry => !entry.directory).length : importedRows.length;

  function folderSiblingQueue(entry: FolderEntryV1): ImportedMedia[] {
    return uniqueCanonicalQueue(entries
      .filter(item => item.rootId === entry.rootId && !item.directory && item.available &&
        item.path.split('/').slice(0, -1).join('/') === path)
      .sort((a, b) => naturalCompare(a.path.split('/').pop() ?? '', b.path.split('/').pop() ?? ''))
      .map(item => mediaForFolderEntry(mediaCatalog, item))
      .filter((item): item is ImportedMedia => item !== undefined && item.available !== false));
  }

  function openEntry(entry: FolderEntryV1) {
    const media = mediaForFolderEntry(mediaCatalog, entry);
    if (!media || !entry.available) return;
    const queue = folderSiblingQueue(entry);
    const queueIndex = queue.findIndex(item => item.id === media.id);
    onBrowseOpen(media, queue.length > 1 ? queue : undefined, queueIndex >= 0 ? queueIndex : undefined,
      queue.length > 1 ? 'folder-directory' : undefined);
  }

  // Compare displayed semantics, not elapsed-time ticks or temporary landscape layout.
  // The nativeID itself is an opaque counter; this private signature is never emitted.
  const projectionCatalog = useMemo(() => {
    const byId = new Map<string, ImportedMedia>();
    const byFolderId = new Map<string, ImportedMedia>();
    const display = new Map<ImportedMedia, unknown[]>();
    for (const item of mediaCatalog) {
      if (!byId.has(item.id)) byId.set(item.id, item);
      const key = JSON.stringify([item.folderRootId, item.id]);
      if (!byFolderId.has(key)) byFolderId.set(key, item);
      display.set(item, [item.id, playerBrowserMediaTitle(item, metadataRecords),
        parseAnimeFilename(item.name).episode, item.available !== false]);
    }
    return {byId, byFolderId, display};
  }, [mediaCatalog, metadataRecords]);
  const projectionHistory = useMemo(() => {
    const byId = new Map<string, typeof history>();
    for (const record of history) {
      const records = byId.get(record.mediaId);
      if (records) records.push(record); else byId.set(record.mediaId, [record]);
    }
    return new Map([...byId].map(([id, records]) => [id, playbackHistoryCaption(id, records)]));
  }, [history]);
  const projectionMedia = (item: ImportedMedia) => [
    ...(projectionCatalog.display.get(item) ?? [item.id, playerBrowserMediaTitle(item, metadataRecords),
      parseAnimeFilename(item.name).episode, item.available !== false]),
    item.id === request.media.id ? 'current' : projectionHistory.get(item.id) ?? '未播放',
  ];
  const projectionSignature = JSON.stringify({
    session: request.sessionId, current: projectionMedia(projectionCatalog.byId.get(request.media.id) ?? request.media),
    mode, rootId, path, query, onlyUnplayed, browsingCollection, canToggleCollection,
    dark, foreground, secondary, accent, playing, duration: formatTime(projectionDuration),
    currentSize: entries.find(entry => (entry.mediaId ?? entry.id) === request.media.id && entry.rootId === request.media.folderRootId)?.size ?? null,
    rows: browsingCollection ? collection.filter(matches).map(projectionMedia) : root
      ? visibleDirectoryChildren.map(entry => {
        const media = projectionCatalog.byId.get(entry.mediaId ?? entry.id);
        return [entry.id, entry.path, entry.directory, entry.available, entry.size, media ? projectionMedia(media) : null];
      }) : importedRows.map(projectionMedia),
    roots: root ? [root.id, root.name, root.issue] : roots.map(item => [item.id, item.name]),
  });
  const [projectionState, setProjectionState] = useState(() => ({
    instance: allocateProjectionInstance(),
    signature: projectionSignature,
    revision: 1,
  }));
  if (projectionState.signature !== projectionSignature) {
    setProjectionState(prev =>
      prev.signature === projectionSignature
        ? prev
        : {instance: prev.instance, signature: projectionSignature, revision: prev.revision + 1},
    );
  }
  const projectionModelID = `orvex-player-projection-model:${projectionState.instance}:${projectionState.revision}`;
  const currentPlaybackCaption = playing === null ? '当前视频' : playing ? '正在播放' : '已暂停';
  const title = browsingCollection ? '同一剧集' : '播放列表';
  const children = browsingCollection ? (
    collection.map((item, index) => {
      if (!matches(item)) return null;
      const selected = index === collectionCurrentIndex;
      return (
        <ThumbnailVisibilityItem key={item.id} itemKey={`player-queue-${item.id}`}>
          {visible => (
            <Pressable
              testID={`player-detail-collection-${item.id}`}
              accessibilityRole="button"
              accessibilityLabel={`${selected ? '当前播放 ' : '播放队列 '} ${item.name}`}
              accessibilityState={{selected}}
              disabled={selected || item.available === false}
              onPress={() => {
                if (collectionMatchesSession) onQueueSelect(index);
                else onBrowseOpen(item, collectionItems, index, 'collection');
              }}
              style={[styles.playerDetailRow, styles.playerDetailVideoRow, selected && styles.playerDetailRowSelected]}
            >
              <View testID={`player-detail-artwork-${item.id}`} style={[styles.playerDetailArtwork, sideBySide ? styles.playerDetailArtworkWide : styles.playerDetailArtworkPhone, dark ? styles.playerDetailArtworkDark : styles.playerDetailArtworkLight]}>
                <OrvexThumbnail pointerEvents="none" mediaId={item.id} relativePath={item.relativePath} fileGrant={item.fileGrant} fileIdentity={item.fileIdentity} folderGrant={item.folderGrant} folderPath={item.folderPath} visible={visible} style={StyleSheet.absoluteFill} />
              </View>
              <View style={styles.playerDetailRowCopy}>
                <Text numberOfLines={portraitChrome ? 2 : 1} style={[styles.settingLabel, {color: selected ? accent : foreground}]}>{playerBrowserMediaTitle(item, metadataRecords)}</Text>
                <Text numberOfLines={1} style={[styles.settingDetail, {color: secondary}]}>{`第 ${parseAnimeFilename(item.name).episode ?? index + 1} 集${selected ? ` · ${portraitChrome ? currentPlaybackCaption : '正在播放'}` : portraitChrome ? ` · ${playbackHistoryCaption(item.id, history)}` : ''}`}</Text>
              </View>
              <Text style={[styles.settingLabel, {color: secondary}]}>{selected ? '●' : '›'}</Text>
            </Pressable>
          )}
        </ThumbnailVisibilityItem>
      );
    })
  ) : root ? (
    <>
      <View style={styles.playerFolderBreadcrumbs}>
        <Pressable accessibilityRole="button" accessibilityLabel="返回播放器目录根列表" onPress={() => navigate(null, '')}>
          <Text style={[styles.folderBreadcrumbText, {color: accent}]}>目录</Text>
        </Pressable>
        <Pressable accessibilityRole="button" accessibilityLabel={`定位到 ${root.name}`} onPress={() => navigate(rootId, '')}>
          <Text style={[styles.folderBreadcrumbText, {color: accent}]}>{` / ${root.name}`}</Text>
        </Pressable>
        {path.split('/').filter(Boolean).map((segment, index, all) => {
          const targetPath = all.slice(0, index + 1).join('/');
          return <Pressable key={targetPath} accessibilityRole="button" accessibilityLabel={`定位到目录 ${segment}`} onPress={() => navigate(rootId, targetPath)}>
            <Text style={[styles.folderBreadcrumbText, {color: accent}]}>{` / ${segment}`}</Text>
          </Pressable>;
        })}
      </View>
      {root.issue ? <Text style={[styles.settingDetail, styles.playerFolderIssue]}>{root.issue}</Text> : null}
      {visibleDirectoryChildren.map(entry => {
        const name = entry.path.split('/').pop() ?? entry.path;
        if (entry.directory) {
          return (
            <Pressable key={entry.id} testID={`player-detail-directory-${entry.id}`} accessibilityRole="button" accessibilityLabel={`打开文件夹 ${name}`} disabled={!entry.available} onPress={() => navigate(rootId, entry.path)} style={styles.playerDetailRow}>
              <Text style={[styles.settingLabel, {color: entry.available ? foreground : secondary}]} numberOfLines={1}>▸ {name}</Text>
              <Text style={[styles.settingLabel, {color: secondary}]}>›</Text>
            </Pressable>
          );
        }
        const media = mediaForFolderEntry(mediaCatalog, entry);
        return (
          <ThumbnailVisibilityItem key={entry.id} itemKey={`player-folder-${entry.id}`}>
            {visible => (
              <Pressable
                accessibilityRole="button"
                testID={`player-detail-entry-${entry.id}`}
                accessibilityLabel={`${(entry.mediaId ?? entry.id) === request.media.id ? '当前播放 ' : '播放 '}${name}`}
                accessibilityState={{selected: (entry.mediaId ?? entry.id) === request.media.id}}
                disabled={!entry.available || !media}
                onPress={() => openEntry(entry)}
                style={[styles.playerDetailRow, styles.playerDetailVideoRow, (entry.mediaId ?? entry.id) === request.media.id && styles.playerDetailRowSelected]}
              >
                <View testID={`player-detail-artwork-${entry.id}`} style={[styles.playerDetailArtwork, sideBySide ? styles.playerDetailArtworkWide : styles.playerDetailArtworkPhone, dark ? styles.playerDetailArtworkDark : styles.playerDetailArtworkLight]}>
                  {media ? <OrvexThumbnail pointerEvents="none" mediaId={media.id} relativePath={media.relativePath} fileGrant={media.fileGrant} fileIdentity={media.fileIdentity} folderGrant={media.folderGrant} folderPath={media.folderPath} visible={visible} style={StyleSheet.absoluteFill} /> : null}
                </View>
                <View style={styles.playerDetailRowCopy}>
                  <Text numberOfLines={portraitChrome ? 2 : 1} style={[styles.settingLabel, {color: (entry.mediaId ?? entry.id) === request.media.id ? accent : foreground}]}>{media ? playerBrowserMediaTitle(media, metadataRecords) : name}</Text>
                  <Text numberOfLines={1} style={[styles.settingDetail, {color: secondary}]}>{(entry.mediaId ?? entry.id) === request.media.id ? portraitChrome ? currentPlaybackCaption : '当前播放' : !entry.available ? '不可用' : portraitChrome ? [playbackHistoryCaption(entry.mediaId ?? entry.id, history), Number.isFinite(entry.size) && entry.size > 0 ? formatBytes(entry.size) : ''].filter(Boolean).join(' · ') : formatBytes(entry.size)}</Text>
                </View>
                <Text style={[styles.settingLabel, {color: secondary}]}>{(entry.mediaId ?? entry.id) === request.media.id ? '●' : '›'}</Text>
              </Pressable>
            )}
          </ThumbnailVisibilityItem>
        );
      })}
      {!filtering && directoryChildren.length === 0 ? <Text style={[styles.settingDetail, {color: secondary}]}>此目录没有可显示的媒体</Text> : null}
    </>
  ) : (
    <>
      {roots.map(item => (
        <Pressable key={item.id} testID={`player-detail-root-${item.id}`} accessibilityRole="button" accessibilityLabel={`打开媒体文件夹 ${item.name}`} onPress={() => navigate(item.id, '')} style={styles.playerDetailRow}>
          <Text numberOfLines={portraitChrome ? 2 : 1} style={[styles.settingLabel, {color: foreground}]}>{item.name}</Text>
          <Text style={[styles.settingLabel, {color: secondary}]}>›</Text>
        </Pressable>
      ))}
      {importedRows.map(item => portraitChrome ? (
        <ThumbnailVisibilityItem key={item.id} itemKey={`portrait-import-${item.id}`}>
          {visible => <Pressable accessibilityRole="button" accessibilityLabel={`播放导入视频 ${item.name}`} accessibilityState={{selected: item.id === request.media.id}} onPress={() => onBrowseOpen(item)} style={[styles.playerDetailRow, styles.playerDetailVideoRow, item.id === request.media.id && styles.playerDetailRowSelected]}>
            <View style={[styles.playerDetailArtwork, styles.playerDetailArtworkPhone, dark ? styles.playerDetailArtworkDark : styles.playerDetailArtworkLight]}><OrvexThumbnail pointerEvents="none" mediaId={item.id} relativePath={item.relativePath} fileGrant={item.fileGrant} fileIdentity={item.fileIdentity} folderGrant={item.folderGrant} folderPath={item.folderPath} visible={visible} style={StyleSheet.absoluteFill} /></View>
            <View style={styles.playerDetailRowCopy}><Text numberOfLines={2} style={[styles.settingLabel, {color: item.id === request.media.id ? accent : foreground}]}>{playerBrowserMediaTitle(item, metadataRecords)}</Text>
              <Text style={[styles.settingDetail, {color: secondary}]}>{item.id === request.media.id ? currentPlaybackCaption : playbackHistoryCaption(item.id, history)}</Text>
            </View><Text style={[styles.settingLabel, {color: secondary}]}>{item.id === request.media.id ? '●' : '›'}</Text>
          </Pressable>}
        </ThumbnailVisibilityItem>
      ) : (
        <Pressable key={item.id} accessibilityRole="button" accessibilityLabel={`播放导入视频 ${item.name}`} onPress={() => onBrowseOpen(item)} style={styles.playerDetailRow}>
          <Text numberOfLines={1} style={[styles.settingLabel, {color: foreground}]}>{playerBrowserMediaTitle(item, metadataRecords)}</Text>
          <Text style={[styles.settingLabel, {color: secondary}]}>›</Text>
        </Pressable>
      ))}
      {!filtering && roots.length === 0 && importedRows.length === 0 ? <Text style={[styles.settingDetail, {color: secondary}]}>还没有可浏览的视频</Text> : null}
    </>
  );

  const content = <View style={styles.playerDetailRows}>{children}
    {filtering && visibleVideoCount === 0 ? <View testID="player-browser-empty">
      <Text accessibilityLiveRegion="polite" style={[styles.settingDetail, {color: secondary}]}>没有匹配的视频</Text>
      <Pressable testID="player-browser-reset" accessibilityRole="button" accessibilityLabel="清除播放器筛选"
        onPress={() => {setQuery(''); setOnlyUnplayed(false);}} style={styles.playerFolderFilterReset}>
        <Text style={[styles.settingLabel, {color: accent}]}>清除筛选</Text>
      </Pressable>
    </View> : null}
  </View>;
  return (
    <View testID="player-detail-folder-browser" nativeID={projectionModelID} collapsable={false} style={[styles.playerFolderBrowser, sideBySide && styles.playerFolderBrowserWide, portraitChrome && styles.portraitPlayerInset]}>
      <View style={styles.playerFolderHeader}>
        <Text style={[styles.sectionTitle, {color: foreground}]}>{title}</Text>
        {canToggleCollection ? (
          <Pressable accessibilityRole="button" accessibilityLabel={browsingCollection ? '浏览文件夹' : '浏览同一剧集'} onPress={() => setMode(browsingCollection ? 'folder' : 'collection')}>
            <Text style={[styles.playerFolderToggle, {color: accent}]}>{browsingCollection ? '文件夹' : '同一剧集'}</Text>
          </Pressable>
        ) : null}
      </View>
      <View testID="player-browser-tools" style={styles.playerBrowserTools}>
        <View testID="player-browser-search-field" style={[styles.playerBrowserControl, styles.playerBrowserSearch]}>
          <OrvexGlassSurface nativeID="orvex-glass-playlist-search" style={StyleSheet.absoluteFill} />
          <OrvexSymbol accessibilityElementsHidden importantForAccessibility="no"
            symbolName="magnifyingglass" pointSize={18} weight={1} tintHex={secondary} style={styles.playerBrowserGlyph} />
          <TextInput testID="player-browser-search" accessibilityLabel="搜索播放列表" value={query}
            onChangeText={setQuery} placeholder="搜索播放列表" placeholderTextColor={secondary}
            returnKeyType="search" autoCorrect={false} style={[styles.playerBrowserInput, {color: foreground}]} />
          {query.length > 0 ? <Pressable testID="player-browser-clear-search" accessibilityRole="button"
            accessibilityLabel="清空播放列表搜索" onPress={() => setQuery('')} style={styles.playerBrowserClear}>
            <OrvexSymbol accessibilityElementsHidden importantForAccessibility="no"
              symbolName="xmark" pointSize={16} weight={1} tintHex={secondary} style={styles.playerBrowserGlyph} />
          </Pressable> : null}
        </View>
        <Pressable testID="player-browser-unplayed" accessibilityRole="switch" accessibilityLabel="播放列表仅未播放"
          accessibilityHint="只显示没有播放记录的视频，保留文件夹入口" accessibilityState={{checked: onlyUnplayed}}
          onPress={() => setOnlyUnplayed(value => !value)}
          style={[styles.playerBrowserControl, styles.playerBrowserFilter, onlyUnplayed && styles.unplayedFilterSelected]}>
          <OrvexGlassSurface nativeID="orvex-glass-playlist-filter" style={StyleSheet.absoluteFill} />
          <Text style={[styles.unplayedFilterLabel, styles.playerBrowserFilterLabel, {color: onlyUnplayed ? accent : foreground}]}>仅未播放</Text>
          <OrvexSymbol accessibilityElementsHidden importantForAccessibility="no"
            symbolName={onlyUnplayed ? "checkmark.circle.fill" : "circle"} pointSize={16} weight={1}
            tintHex={onlyUnplayed ? accent : secondary} style={styles.playerBrowserGlyph} />
        </Pressable>
      </View>
      {sideBySide ? (
        <ThumbnailVisibilityViewport
          testID="player-detail-folder-list"
          scrollable
          showsVerticalScrollIndicator
          style={styles.playerFolderList}
        >
          {content}
        </ThumbnailVisibilityViewport>
      ) : content}
    </View>
  );
}

function QueueStepButton({
  label,
  disabled,
  foreground,
  accent,
  onPress,
}: {
  label: string;
  disabled: boolean;
  foreground: string;
  accent: string;
  onPress: () => void;
}) {
  const queueButtonTextStyle = {color: disabled ? '#7C8795' : accent || foreground};
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={label}
      accessibilityState={{disabled}}
      disabled={disabled}
      onPress={onPress}
      style={[styles.playbackQueueButton, disabled && styles.playerOptionDisabled]}
    >
      <OrvexGlassSurface style={StyleSheet.absoluteFill} />
      <Text style={[styles.playbackQueueButtonText, queueButtonTextStyle]}>{label}</Text>
    </Pressable>
  );
}

function PlayerOption({
  label,
  selected,
  disabled = false,
  hint,
  foreground,
  accent,
  onPress,
}: {
  label: string;
  selected: boolean;
  disabled?: boolean;
  hint?: string;
  foreground: string;
  accent: string;
  onPress: () => void;
}) {
  return (
    <Pressable
      accessibilityRole="radio"
      accessibilityLabel={label}
      accessibilityHint={hint}
      accessibilityState={{checked: selected}}
      disabled={disabled}
      onPress={onPress}
      style={[styles.playerOption, disabled && styles.playerOptionDisabled, selected && {borderColor: accent, backgroundColor: `${accent}24`}]}
    >
      <Text style={[styles.playerOptionText, {color: selected ? accent : foreground}]}>{label}</Text>
    </Pressable>
  );
}

function SettingsGroup({
  title,
  dark,
  foreground,
  children,
}: {
  title: string;
  dark: boolean;
  foreground: string;
  children: React.ReactNode;
}) {
  return (
    <View style={styles.settingsGroup}>
      <Text style={[styles.sectionTitle, { color: foreground }]}>{title}</Text>
      <SurfaceCard dark={dark} contentStyle={styles.settingsCard}>
        {children}
      </SurfaceCard>
    </View>
  );
}

function SettingRow({
  title,
  detail,
  status,
  foreground,
  secondary,
}: {
  title: string;
  detail: string;
  status: string;
  foreground: string;
  secondary: string;
}) {
  return (
    <View style={styles.settingRow}>
      <View style={styles.settingCopy}>
        <Text style={[styles.settingLabel, { color: foreground }]}>
          {title}
        </Text>
        {detail.length > 0 ? (
          <Text style={[styles.settingDetail, { color: secondary }]}>
            {detail}
          </Text>
        ) : null}
      </View>
      {status.length > 0 ? (
        <Text style={[styles.statusBadge, { color: secondary }]}>{status}</Text>
      ) : null}
    </View>
  );
}

function PlaybackDefaultsSettings({
  dark,
  foreground,
  secondary,
  accent,
  onReopenBehaviorChange,
  onAutoNextChange,
  onTouchGesturesChange,
  miniPlayerEnabled, miniPlayerReady, miniPlayerIssue, onMiniPlayerEnabledChange,
}: {
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  onReopenBehaviorChange: (behavior: ReopenBehavior) => void;
  onAutoNextChange: (enabled: boolean) => void;
  onTouchGesturesChange: (enabled: boolean) => void;
  miniPlayerEnabled: boolean; miniPlayerReady: boolean; miniPlayerIssue: string; onMiniPlayerEnabledChange: (enabled: boolean) => void;
}) {
  const {preferences, ready, issue, update} = usePlayerPreferencesEditor();
  const reopenAnchor = useRef<React.ComponentRef<typeof View>>(null);
  const rateAnchor = useRef<React.ComponentRef<typeof View>>(null);
  const fitAnchor = useRef<React.ComponentRef<typeof View>>(null);

  function chooseRate() {
    const rates: PlaybackRate[] = [0.5, 0.75, 1, 1.25, 1.5, 2];
    const options = [
      ...rates.map(rate => `${rate === preferences.rate ? '✓ ' : ''}${rate}×`),
      '取消',
    ];
    const anchor = findNodeHandle(rateAnchor.current);
    ActionSheetIOS.showActionSheetWithOptions(
      {
        title: '默认播放速度',
        options,
        cancelButtonIndex: options.length - 1,
        anchor: anchor ?? undefined,
        userInterfaceStyle: dark ? 'dark' : 'light',
        tintColor: accent,
      },
      index => {
        const selectedRate = rates[index];
        if (selectedRate !== undefined) update({rate: selectedRate});
      },
    );
  }

  function chooseReopenBehavior() {
    const behaviors: {value: ReopenBehavior; label: string}[] = [
      {value: 'resume', label: '继续上次进度'},
      {value: 'ask', label: '每次询问'},
      {value: 'restart', label: '从头开始'},
    ];
    const options = [
      ...behaviors.map(behavior => `${behavior.value === (preferences.reopen ?? 'resume') ? '✓ ' : ''}${behavior.label}`),
      '取消',
    ];
    const anchor = findNodeHandle(reopenAnchor.current);
    ActionSheetIOS.showActionSheetWithOptions(
      {
        title: '重新打开视频',
        options,
        cancelButtonIndex: options.length - 1,
        anchor: anchor ?? undefined,
        userInterfaceStyle: dark ? 'dark' : 'light',
        tintColor: accent,
      },
      index => {
        const selectedBehavior = behaviors[index]?.value;
        if (selectedBehavior !== undefined) {
          onReopenBehaviorChange(selectedBehavior);
          update({reopen: selectedBehavior});
        }
      },
    );
  }

  function chooseFit() {
    const fits: {value: VideoFit; label: string}[] = [
      {value: 'full', label: '完整显示'},
      {value: 'fill', label: '填满画面'},
    ];
    const options = [
      ...fits.map(option => `${option.value === preferences.fit ? '✓ ' : ''}${option.label}`),
      '取消',
    ];
    const anchor = findNodeHandle(fitAnchor.current);
    ActionSheetIOS.showActionSheetWithOptions(
      {
        title: '默认画面适配',
        options,
        cancelButtonIndex: options.length - 1,
        anchor: anchor ?? undefined,
        userInterfaceStyle: dark ? 'dark' : 'light',
        tintColor: accent,
      },
      index => {
        const selectedFit = fits[index]?.value;
        if (selectedFit !== undefined) update({fit: selectedFit});
      },
    );
  }

  return (
    <>
      <View ref={reopenAnchor} collapsable={false}>
        <PreferenceSettingRow
          title="重新打开视频"
          value={ready
            ? preferences.reopen === 'ask'
              ? '每次询问'
              : preferences.reopen === 'restart'
                ? '从头开始'
                : '继续上次进度'
            : '读取中…'}
          detail="再次打开时决定是否恢复上次进度。"
          foreground={foreground}
          secondary={secondary}
          onPress={chooseReopenBehavior}
          disabled={!ready}
        />
      </View>
      <View style={styles.settingDivider} />
      <View style={styles.settingRow}>
        <View style={styles.settingCopy}>
          <Text style={[styles.settingLabel, {color: foreground}]}>迷你播放器</Text>
          <Text style={[styles.settingDetail, {color: secondary}]}>{miniPlayerIssue || '退出播放页后暂停并收起到小条；关闭后退出会停止播放。'}</Text>
        </View>
        <Switch accessibilityLabel="迷你播放器" value={miniPlayerEnabled} disabled={!miniPlayerReady} onValueChange={onMiniPlayerEnabledChange} trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}} />
      </View>
      <View style={styles.settingDivider} />
      <View style={styles.settingRow}>
        <View style={styles.settingCopy}>
          <Text style={[styles.settingLabel, {color: foreground}]}>触控手势</Text>
          <Text style={[styles.settingDetail, {color: secondary}]}>双击播放/暂停、横滑定位、长按临时 2×，左右竖滑调节亮度与系统音量。</Text>
        </View>
        <Switch
          accessibilityLabel="触控手势"
          accessibilityHint="开启播放器画面上的双击、拖动、长按及竖向滑动操作"
          value={preferences.touchGestures}
          disabled={!ready}
          onValueChange={enabled => {
            onTouchGesturesChange(enabled);
            update({touchGestures: enabled});
          }}
          trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}}
        />
      </View>
      <View style={styles.settingDivider} />
      <View style={styles.settingRow}>
        <View style={styles.settingCopy}>
          <Text style={[styles.settingLabel, {color: foreground}]}>自动播放下一集</Text>
          <Text style={[styles.settingDetail, {color: secondary}]}>
            仅在同一确认作品中下一集集号连续且唯一时自动推进。
          </Text>
        </View>
        <Switch
          accessibilityLabel="自动播放下一集"
          accessibilityHint="只在同一作品的相邻分集之间自动推进"
          value={preferences.autoNext}
          disabled={!ready}
          onValueChange={enabled => {
            onAutoNextChange(enabled);
            update({autoNext: enabled});
          }}
          trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}}
        />
      </View>
      <View style={styles.settingDivider} />
      <View ref={rateAnchor} collapsable={false}>
        <PreferenceSettingRow
          title="默认播放速度"
          value={ready ? `${preferences.rate}×` : '读取中…'}
          detail={issue}
          foreground={foreground}
          secondary={secondary}
          onPress={chooseRate}
          disabled={!ready}
        />
      </View>
      <View style={styles.settingDivider} />
      <View ref={fitAnchor} collapsable={false}>
        <PreferenceSettingRow
          title="默认画面适配"
          value={ready ? (preferences.fit === 'fill' ? '填满画面' : '完整显示') : '读取中…'}
          detail={ready && preferences.fit === 'fill' ? '填满画面可能裁切边缘。' : ''}
          foreground={foreground}
          secondary={secondary}
          onPress={chooseFit}
          disabled={!ready}
        />
      </View>
    </>
  );
}

function PreferenceSettingRow({
  title,
  value,
  detail,
  foreground,
  secondary,
  onPress,
  disabled,
}: {
  title: string;
  value: string;
  detail: string;
  foreground: string;
  secondary: string;
  onPress: () => void;
  disabled: boolean;
}) {
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={`${title}，${value}`}
      disabled={disabled}
      onPress={onPress}
      style={styles.preferenceSettingRow}
    >
      <View style={styles.settingCopy}>
        <Text style={[styles.settingLabel, {color: foreground}]}>{title}</Text>
        {detail ? <Text style={[styles.settingDetail, {color: secondary}]}>{detail}</Text> : null}
      </View>
      <Text style={[styles.preferenceSettingValue, {color: secondary}]}>{value}  ›</Text>
    </Pressable>
  );
}

function TabButton({
  item,
  selected,
  foreground,
  accent,
  wide,
  largeText,
  onPress,
}: {
  item: (typeof tabs)[number];
  selected: boolean;
  foreground: string;
  accent: string;
  wide: boolean;
  largeText: boolean;
  onPress: () => void;
}) {
  return (
    <Pressable
      testID={`tab-${item.id}`}
      accessibilityRole="tab"
      accessibilityLabel={item.label}
      accessibilityState={{ selected }}
      onPress={onPress}
      style={[styles.tabButton, wide && styles.tabButtonWide, {overflow: 'hidden'}, selected && { backgroundColor: `${accent}20`, borderRadius: 28, borderWidth: StyleSheet.hairlineWidth, borderColor: `${accent}50` }]}
    >
      <OrvexSymbol
        accessibilityElementsHidden
        importantForAccessibility="no"
        symbolName={selected ? item.selectedIcon : item.icon}
        pointSize={wide ? 23 : 21}
        weight={selected ? 3 : 1}
        tintHex={selected ? accent : foreground}
        style={wide ? styles.tabIconWide : styles.tabIcon}
      />
      <Text
        numberOfLines={2}
        style={[
          styles.tabLabel,
          wide && styles.tabLabelWide,
          { color: selected ? accent : foreground },
          selected && styles.tabLabelSelected,
        ]}
      >
        {largeText && item.id === 'history' ? '播放\n记录' : item.label}
      </Text>
    </Pressable>
  );
}


export default App;
