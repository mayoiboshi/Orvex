import {useCallback, useEffect, useMemo, useRef, useState} from 'react';
import AsyncStorage from '@react-native-async-storage/async-storage';
import {Alert} from 'react-native';

const PENDING_FOLDER_DELETE_KEY = 'orvex_pending_folder_delete_root_id_v1';

import {CatalogResetRecoveryError, loadCatalogRecords, resetCatalogRecords} from '../media/catalogReset';
import {downloadBridge} from '../downloads/downloadBridge';
import {type FileReferenceGrant, loadFileReferenceGrants, removeFileReferenceGrant, saveFileReferenceGrant} from '../media/fileReferenceStore';
import {folderAccess, type FolderAccessLease} from '../media/folderAccess';
import {
  canReauthorizeFolderRoot,
  createStableFolderId,
  emptyFolderLibrary,
  findExistingFolderRoot,
  findManagedDownloadsRoot,
  type FolderLibraryV1,
  type FolderRootV1,
  naturalCompare,
  reconcileFolderScan,
  saveFolderLibrary,
  scanFolderTree,
} from '../media/folderLibrary';
import {emptyLibraryState, type LibraryStateV1} from '../media/libraryState';
import {LibraryStorageProtectionError, saveLibrary} from '../media/libraryStore';
import {attachReferenceAccess, attachReferenceAccessIndexed, createReferenceAccessIndex, folderCanonicalHint} from '../media/referenceAccess';
import {
  buildFolderMediaIdLookup,
  canonicalCandidates,
  type FolderMediaInput,
  ingestReference,
  pruneRemovedFolderEntries,
  reconcileFolderMediaBatch,
  removeReferenceSource,
  resolveFolderMediaId,
} from '../media/referenceCatalog';
import {revokeSubtitleDirectoryRootTrust} from '../subtitles/subtitleDirectoryTrustStore';
import type {ImportCounts} from '../ui/ImportToast';

export type MediaCatalogCallbacks = {
  isResetEligible: () => boolean;
  onActiveFolderRemoved: (rootId: string) => void;
  onCatalogResetStart: () => void;
  onClearQueuedEvents: () => void;
  onReplayQueuedEvents: () => void;
  onHistoryCleared?: () => void;
};

export function useMediaCatalog(callbacks: MediaCatalogCallbacks) {
  const [library, setLibrary] = useState<LibraryStateV1>(emptyLibraryState);
  const [folderIndex, setFolderIndex] = useState<FolderLibraryV1>({schemaVersion: 1, roots: [], entries: []});
  const [referenceGrants, setReferenceGrants] = useState<Record<string, FileReferenceGrant>>({});
  const [importToast, setImportToast] = useState<ImportCounts | null>(null);
  const expireImportToast = useCallback((counts: ImportCounts) => {
    setImportToast(current => current === counts ? null : current);
  }, []);
  const [folderBusy, setFolderBusy] = useState(false);
  const [folderIssue, setFolderIssue] = useState('');
  const [folderScanProgress, setFolderScanProgress] = useState<{rootId: string; folders: number; videos: number} | null>(null);
  const [libraryReady, setLibraryReady] = useState(false);
  const [storageIssue, setStorageIssue] = useState('');
  const [catalogResetBusy, setCatalogResetBusy] = useState(false);
  const [catalogResetMessage, setCatalogResetMessage] = useState('');

  const referenceGrantsRef = useRef<Record<string, FileReferenceGrant>>({});
  const catalogMutationQueue = useRef<Promise<unknown>>(Promise.resolve());
  const referencePickerBusy = useRef(false);
  const catalogPublishing = useRef(false);
  const referenceStoreHealthy = useRef(true);
  const referenceOpenSequence = useRef(0);
  const libraryRef = useRef(library);
  const folderIndexRef = useRef(folderIndex);
  const folderOperationRef = useRef(0);
  const folderCancellationRef = useRef<number | null>(null);
  const libraryReadyRef = useRef(false);
  const persistQueueRef = useRef<Promise<void>>(Promise.resolve());
  const pendingHistoryOpsRef = useRef<Array<(prev: LibraryStateV1) => LibraryStateV1>>([]);
  const pendingManagedSyncPathsRef = useRef<string[]>([]);
  const folderScanQueueRef = useRef<Promise<unknown>>(Promise.resolve());
  const catalogEpochRef = useRef(0);
  const catalogResetLock = useRef(false);
  const catalogResetRunning = useRef(false);
  const callbacksRef = useRef(callbacks);
  callbacksRef.current = callbacks;

  const libraryMediaWithFolderGrants = useMemo(() => {
    const index = createReferenceAccessIndex(library.catalogSources, folderIndex);
    return library.media.map(media => attachReferenceAccessIndexed(media, index, referenceGrants));
  }, [folderIndex, library.catalogSources, library.media, referenceGrants]);
  const joinedFolderEntries = useMemo(() => {
    const mediaIdLookup = buildFolderMediaIdLookup(library.media, library.catalogSources);
    return folderIndex.entries.map(entry => ({
      ...entry,
      mediaId: mediaIdLookup.get(`${entry.rootId}:${entry.id}`) ?? entry.id,
    }));
  }, [folderIndex.entries, library.catalogSources, library.media]);
  const availableLibraryMedia = useMemo(
    () => libraryMediaWithFolderGrants.filter(media => media.available !== false),
    [libraryMediaWithFolderGrants],
  );

  function persistSnapshot(snapshot: LibraryStateV1) {
    if (catalogResetLock.current) return;
    persistQueueRef.current = persistQueueRef.current
      .catch(() => undefined)
      .then(() => saveLibrary(snapshot))
      .catch(error => {
        setStorageIssue(
          error instanceof LibraryStorageProtectionError
            ? '媒体库快照异常或版本不受支持；已拒绝覆盖已有记录。'
            : '播放记录保存失败；请检查设备可用空间。',
        );
      });
  }

  function applyHistoryMutation(updater: (prev: LibraryStateV1) => LibraryStateV1) {
    if (catalogResetLock.current) return;
    if (catalogPublishing.current) {
      pendingHistoryOpsRef.current.push(updater);
      return;
    }
    const next = updater(libraryRef.current);
    libraryRef.current = next;
    setLibrary(next);
    persistSnapshot(next);
  }
  const applyHistoryMutationRef = useRef(applyHistoryMutation);
  applyHistoryMutationRef.current = applyHistoryMutation;

  function updateLibrary(next: LibraryStateV1) {
    if (catalogResetLock.current || catalogPublishing.current) return;
    libraryRef.current = next;
    setLibrary(next);
    persistSnapshot(next);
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

  const verifyCandidateRef = useRef(verifyCandidate);
  verifyCandidateRef.current = verifyCandidate;

  async function publishCatalog(next: LibraryStateV1, epoch: number, pruneOrphanHistory = false) {
    if (epoch !== catalogEpochRef.current || catalogResetLock.current) return false;
    catalogPublishing.current = true;
    try {
      await persistQueueRef.current;
      if (epoch !== catalogEpochRef.current || catalogResetLock.current) return false;
      const survivingIds = pruneOrphanHistory ? new Set(next.media.map(item => item.id)) : null;
      const snapshot = {
        ...next,
        history: survivingIds
          ? libraryRef.current.history.filter(row => survivingIds.has(row.mediaId))
          : libraryRef.current.history,
      };
      await saveLibrary(snapshot);
      if (epoch !== catalogEpochRef.current || catalogResetLock.current) return false;
      libraryRef.current = snapshot; setLibrary(snapshot);
      return true;
    } finally {
      catalogPublishing.current = false;
      if (catalogResetLock.current) {
        pendingHistoryOpsRef.current = [];
        callbacksRef.current.onClearQueuedEvents();
      } else {
        const queuedOps = pendingHistoryOpsRef.current.splice(0);
        if (queuedOps.length > 0) {
          let updated = libraryRef.current;
          for (const op of queuedOps) updated = op(updated);
          libraryRef.current = updated;
          setLibrary(updated);
          persistSnapshot(updated);
        }
        callbacksRef.current.onReplayQueuedEvents();
      }
    }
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
        let hydratedFolderSnapshot = folderSnapshot;
        if (typeof folderAccess?.acquire === 'function') {
          let rootsUpdated = false;
          const migratedRoots = [...folderSnapshot.roots];
          for (let index = 0; index < migratedRoots.length; index += 1) {
            const root = migratedRoots[index];
            if (!root.identity?.startsWith('location:')) continue;
            let lease: FolderAccessLease | undefined;
            try {
              lease = await folderAccess.acquire(root.grant);
              if (!active || loadEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
              if (lease.isAppContainer === true &&
                  ((lease.identity && lease.identity !== root.identity) ||
                   (lease.grant && lease.grant !== root.grant))) {
                migratedRoots[index] = {
                  ...root,
                  ...(lease.grant ? {grant: lease.grant} : {}),
                  ...(lease.identity ? {identity: lease.identity} : {}),
                };
                rootsUpdated = true;
              }
            } catch {
              // Keep existing root unchanged if unavailable at startup.
            } finally {
              if (lease?.handle && typeof folderAccess?.release === 'function') {
                await folderAccess.release(lease.handle).catch(() => undefined);
              }
            }
          }
          if (rootsUpdated) {
            hydratedFolderSnapshot = await serializeCatalog(async () => {
              if (loadEpoch !== catalogEpochRef.current || catalogResetLock.current) return folderIndexRef.current;
              const updated = {
                ...folderSnapshot,
                roots: folderSnapshot.roots.map(item => migratedRoots.find(row => row.id === item.id) ?? item),
              };
              await saveFolderLibrary(updated);
              return updated;
            });
            if (!active || loadEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
          }
        }
        let hydratedSnapshot = snapshot;
        const pendingDeleteRootId = await AsyncStorage.getItem(PENDING_FOLDER_DELETE_KEY).catch(() => null);
        if (pendingDeleteRootId) {
          if (!active || loadEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
          const cleanedFolderSnapshot: FolderLibraryV1 = {
            schemaVersion: 1,
            roots: hydratedFolderSnapshot.roots.filter(item => item.id !== pendingDeleteRootId),
            entries: hydratedFolderSnapshot.entries.filter(item => item.rootId !== pendingDeleteRootId),
          };
          if (cleanedFolderSnapshot.roots.length !== hydratedFolderSnapshot.roots.length ||
              cleanedFolderSnapshot.entries.length !== hydratedFolderSnapshot.entries.length) {
            await saveFolderLibrary(cleanedFolderSnapshot);
            hydratedFolderSnapshot = cleanedFolderSnapshot;
          }
          hydratedSnapshot = pruneRemovedFolderEntries(hydratedSnapshot, pendingDeleteRootId, new Set());
          await AsyncStorage.removeItem(PENDING_FOLDER_DELETE_KEY).catch(() => undefined);
        }
        referenceGrantsRef.current = grants; setReferenceGrants(grants);
        folderIndexRef.current = hydratedFolderSnapshot;
        setFolderIndex(hydratedFolderSnapshot);
        libraryRef.current = hydratedSnapshot;
        const batchInputs: FolderMediaInput[] = [];
        for (const entry of hydratedFolderSnapshot.entries) {
          if (entry.directory) continue;
          const verifiedMatchMediaId = resolveFolderMediaId(hydratedSnapshot, entry.rootId, entry.id)
            ? undefined
            : await verifyCandidateRef.current(folderCanonicalHint(entry));
          if (!active || loadEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
          batchInputs.push({
            rootId: entry.rootId,
            entryId: entry.id,
            path: entry.path,
            name: entry.path.split('/').pop() ?? entry.path,
            importedAtMs: entry.modifiedAtMs,
            available: entry.available,
            canonicalIdentity: folderCanonicalHint(entry),
            verifiedMatchMediaId,
          });
        }
        const merged = reconcileFolderMediaBatch(hydratedSnapshot, batchInputs).state;
        libraryRef.current = merged;
        setLibrary(merged);
        if (JSON.stringify(merged) !== JSON.stringify(snapshot)) persistSnapshot(merged);
        libraryReadyRef.current = true;
        setLibraryReady(true);
        callbacksRef.current.onReplayQueuedEvents();
        const queuedSyncs = pendingManagedSyncPathsRef.current.splice(0);
        for (const syncHint of queuedSyncs) {
          syncManagedDownloadsFolderRef.current(syncHint || undefined).catch(() => undefined);
        }
      })
      .catch(error => {
        if (!active || loadEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
        catalogResetLock.current = true;
        setCatalogResetMessage(error instanceof CatalogResetRecoveryError
          ? '上次已确认的清空尚未完成，可重试清空记录；记录操作已暂停。'
          : '媒体记录读取失败，未更改记录；请重启应用重试。');
        setStorageIssue('媒体库读取失败；未覆盖已有记录。');
        callbacksRef.current.onReplayQueuedEvents();
      });
    return () => {
      active = false;
    };
  }, []);

  async function syncManagedDownloadsFolder(targetPathHint?: string) {
    if (catalogResetLock.current || !downloadBridge.isSupported()) return undefined;
    if (!libraryReadyRef.current) {
      pendingManagedSyncPathsRef.current.push(targetPathHint ?? '');
      return undefined;
    }
    const managed = await downloadBridge.ensureManagedDownloadsBookmark().catch(() => null);
    if (!managed) return undefined;

    let probeLease: FolderAccessLease | undefined;
    let targetRoot: FolderRootV1 | undefined;
    try {
      probeLease = await folderAccess.acquire(managed.grant);
      const identity = probeLease.identity;
      const grant = probeLease.grant ?? managed.grant;
      targetRoot = findManagedDownloadsRoot(folderIndexRef.current.roots, {
        grant,
        managedGrant: managed.grant,
        identity,
      });
      if (!targetRoot) {
        const topEntries = await folderAccess.list(probeLease.handle, '');
        if (topEntries.length === 0 && !targetPathHint) return undefined;
        const createdRoot: FolderRootV1 = {
          id: createStableFolderId(),
          name: managed.name,
          grant,
          ...(identity ? {identity} : {}),
        };
        targetRoot = await serializeCatalog(async () => {
          if (catalogResetLock.current) return undefined;
          const existing = findManagedDownloadsRoot(folderIndexRef.current.roots, {
            grant,
            managedGrant: managed.grant,
            identity,
          });
          if (existing) return existing;
          const nextIndex = {
            ...folderIndexRef.current,
            roots: [...folderIndexRef.current.roots, createdRoot],
          };
          await saveFolderLibrary(nextIndex);
          folderIndexRef.current = nextIndex;
          setFolderIndex(nextIndex);
          return createdRoot;
        });
      } else if ((identity && targetRoot.identity !== identity) || targetRoot.grant !== grant) {
        const matchedRootId = targetRoot.id;
        targetRoot = await serializeCatalog(async () => {
          if (catalogResetLock.current) return undefined;
          const currentRoot = folderIndexRef.current.roots.find(row => row.id === matchedRootId);
          if (!currentRoot) return undefined;
          const refreshedRoot: FolderRootV1 = {
            ...currentRoot,
            grant,
            ...(identity ? {identity} : {}),
          };
          const nextIndex = {
            ...folderIndexRef.current,
            roots: folderIndexRef.current.roots.map(row => (row.id === matchedRootId ? refreshedRoot : row)),
          };
          await saveFolderLibrary(nextIndex);
          folderIndexRef.current = nextIndex;
          setFolderIndex(nextIndex);
          return refreshedRoot;
        });
      }
    } catch {
      return undefined;
    } finally {
      if (probeLease) folderAccess.release(probeLease.handle).catch(() => undefined);
    }

    if (!targetRoot) return undefined;
    await enqueueFolderScan(() => scanFolderRoot(targetRoot!, false));

    if (!targetPathHint) return undefined;
    const managedMarker = '/OrvexDownloads/';
    const markerIdx = targetPathHint.indexOf(managedMarker);
    const relativeHint = markerIdx >= 0 ? targetPathHint.slice(markerIdx + managedMarker.length) : '';
    const baseName = targetPathHint.split('/').filter(Boolean).pop() ?? '';
    if (!baseName && !relativeHint) return undefined;

    const latestRoot = folderIndexRef.current.roots.find(row => row.id === targetRoot!.id) ?? targetRoot;
    const candidates = libraryRef.current.media
      .filter(item =>
        item.folderRootId === latestRoot.id &&
        item.folderPath &&
        (relativeHint
          ? (item.folderPath === relativeHint || item.folderPath.startsWith(`${relativeHint}/`))
          : (item.folderPath === baseName || item.folderPath.startsWith(`${baseName}/`))),
      )
      .sort((a, b) => naturalCompare(a.folderPath ?? a.name, b.folderPath ?? b.name));
    const chosen = candidates[0];
    return chosen
      ? attachReferenceAccess(chosen, libraryRef.current, folderIndexRef.current, referenceGrantsRef.current)
      : undefined;
  }

  const syncManagedDownloadsFolderRef = useRef(syncManagedDownloadsFolder);
  syncManagedDownloadsFolderRef.current = syncManagedDownloadsFolder;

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
        let verifiedMatchMediaId = await verifyCandidate(selected.canonicalIdentity);
        if (!verifiedMatchMediaId && selected.canonicalIdentity) {
          const candidates = canonicalCandidates(libraryRef.current, selected.canonicalIdentity);
          if (candidates.length === 1) {
            const candidateId = candidates[0];
            const hasMatchingRefSource = (libraryRef.current.catalogSources ?? []).some(
              source => source.kind === 'reference' && source.mediaId === candidateId && source.canonicalIdentity === selected.canonicalIdentity,
            );
            if (hasMatchingRefSource) verifiedMatchMediaId = candidateId;
          }
        }
        if (!isCurrent()) return undefined;
        const existing = verifiedMatchMediaId ? libraryRef.current.catalogSources?.find(source =>
          source.kind === 'reference' && source.mediaId === verifiedMatchMediaId && source.canonicalIdentity === selected.canonicalIdentity) : undefined;
        const sourceId = existing?.kind === 'reference' ? existing.sourceId : createStableFolderId();
        await saveFileReferenceGrant(sourceId, selected);
        if (epoch !== catalogEpochRef.current || catalogResetLock.current) return undefined;
        const result = ingestReference(libraryRef.current, {
          sourceId,
          proposedMediaId: createStableFolderId(),
          name: selected.name,
          importedAtMs: Date.now(),
          canonicalIdentity: selected.canonicalIdentity,
          verifiedMatchMediaId,
        });
        const wasImported = libraryRef.current.media.some(item => item.id === result.mediaId);
        if (!await publishCatalog(result.state, epoch)) return undefined;
        referenceGrantsRef.current = {...referenceGrantsRef.current, [sourceId]: selected};
        setReferenceGrants(referenceGrantsRef.current);
        return {added: wasImported ? 0 : 1, alreadyImported: wasImported ? 1 : 0};
      });
      if (imported && isCurrent()) setImportToast(imported);
    } catch {
      if (isCurrent()) Alert.alert('未能添加视频引用', '未复制或删除视频。请确认原文件可访问后重试。');
    } finally {
      referencePickerBusy.current = false;
    }
  }

  function enqueueFolderScan<T>(task: () => Promise<T>): Promise<T> {
    const queued = folderScanQueueRef.current.catch(() => undefined).then(task);
    folderScanQueueRef.current = queued;
    return queued;
  }

  async function scanFolderRoot(root: FolderRootV1, showImportToast = false) {
    if (catalogResetLock.current) return;
    const operation = ++folderOperationRef.current;
    const scanEpoch = catalogEpochRef.current;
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
        const committedIndex = {
          ...nextIndex,
          roots: folderIndexRef.current.roots.map(item => item.id === root.id ? nextIndex.roots.find(row => row.id === root.id)! : item),
          entries: [...folderIndexRef.current.entries.filter(item => item.rootId !== root.id), ...nextIndex.entries.filter(item => item.rootId === root.id)],
        };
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
          batchInputs.push({
            rootId: root.id,
            entryId: entry.id,
            path: entry.path,
            name: entry.path.split('/').pop() ?? entry.path,
            importedAtMs: entry.modifiedAtMs,
            available: entry.available,
            canonicalIdentity: folderCanonicalHint(entry),
            verifiedMatchMediaId,
          });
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
        await serializeCatalog(async () => {
          if (scanEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
          const nextIndex = {
            ...folderIndexRef.current,
            roots: folderIndexRef.current.roots.map(item => item.id === root.id ? {...item, issue: message} : item),
          };
          await saveFolderLibrary(nextIndex);
          folderIndexRef.current = nextIndex;
          setFolderIndex(nextIndex);
        }).catch(() => setFolderIssue('文件夹索引保存失败，请检查设备可用空间。'));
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
    if (catalogResetLock.current || !libraryReadyRef.current) return;
    const operationEpoch = catalogEpochRef.current;
    try {
      const selected = await folderAccess.pick();
      if (!selected || operationEpoch !== catalogEpochRef.current || catalogResetLock.current) return;
      const duplicate = findExistingFolderRoot(folderIndexRef.current.roots, selected);
      if (duplicate) {
        const refreshedDuplicate = await serializeCatalog(async () => {
          if (operationEpoch !== catalogEpochRef.current || catalogResetLock.current) return undefined;
          const current = folderIndexRef.current.roots.find(row => row.id === duplicate.id);
          if (!current) return undefined;
          const nextRoot: FolderRootV1 = {
            ...current,
            name: selected.name,
            grant: selected.grant,
            ...(selected.identity ? {identity: selected.identity} : {}),
            issue: undefined,
          };
          const nextIndex = {
            ...folderIndexRef.current,
            roots: folderIndexRef.current.roots.map(row => (row.id === duplicate.id ? nextRoot : row)),
          };
          await saveFolderLibrary(nextIndex);
          folderIndexRef.current = nextIndex;
          setFolderIndex(nextIndex);
          return nextRoot;
        });
        if (refreshedDuplicate && operationEpoch === catalogEpochRef.current && !catalogResetLock.current) {
          setFolderIssue(`“${refreshedDuplicate.name}” 已在文件夹媒体库中，已更新授权并重新扫描。`);
          await enqueueFolderScan(() => scanFolderRoot(refreshedDuplicate, true));
        }
        return;
      }
      const root: FolderRootV1 = {
        id: createStableFolderId(),
        name: selected.name,
        grant: selected.grant,
        ...(selected.identity ? {identity: selected.identity} : {}),
      };
      const persistedRoot = await serializeCatalog(async () => {
        if (operationEpoch !== catalogEpochRef.current || catalogResetLock.current) return undefined;
        const existing = findExistingFolderRoot(folderIndexRef.current.roots, selected);
        if (existing) return existing;
        const nextIndex = {...folderIndexRef.current, roots: [...folderIndexRef.current.roots, root]};
        await saveFolderLibrary(nextIndex);
        folderIndexRef.current = nextIndex;
        setFolderIndex(nextIndex);
        return root;
      });
      if (persistedRoot && operationEpoch === catalogEpochRef.current && !catalogResetLock.current) {
        await enqueueFolderScan(() => scanFolderRoot(persistedRoot, true));
      }
    } catch (error) {
      setFolderIssue(error instanceof Error ? error.message : '无法添加文件夹');
    }
  }

  async function reauthorizeFolderRoot(root: FolderRootV1) {
    if (catalogResetLock.current || !libraryReadyRef.current) return;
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
      const updated = await serializeCatalog(async () => {
        if (operationEpoch !== catalogEpochRef.current || catalogResetLock.current) return undefined;
        const currentRoot = folderIndexRef.current.roots.find(item => item.id === root.id);
        if (!currentRoot) return undefined;
        const nextRoot: FolderRootV1 = {
          ...currentRoot,
          name: selected.name,
          grant: selected.grant,
          ...(selected.identity ? {identity: selected.identity} : {}),
          issue: undefined,
        };
        const nextIndex = {
          ...folderIndexRef.current,
          roots: folderIndexRef.current.roots.map(item => (item.id === root.id ? nextRoot : item)),
        };
        await saveFolderLibrary(nextIndex);
        folderIndexRef.current = nextIndex;
        setFolderIndex(nextIndex);
        return nextRoot;
      });
      if (updated && operationEpoch === catalogEpochRef.current && !catalogResetLock.current) {
        await scanFolderRoot(updated);
      }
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
    if (catalogResetLock.current || !libraryReadyRef.current || folderBusy) return;
    const operation = ++folderOperationRef.current;
    const operationEpoch = catalogEpochRef.current;
    setFolderBusy(true);
    setFolderIssue('');
    try {
      await AsyncStorage.setItem(PENDING_FOLDER_DELETE_KEY, root.id).catch(() => undefined);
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
        callbacksRef.current.onActiveFolderRemoved(root.id);
        const nextLibrary = pruneRemovedFolderEntries(libraryRef.current, root.id, new Set());
        await publishCatalog(nextLibrary, operationEpoch, true);
        await AsyncStorage.removeItem(PENDING_FOLDER_DELETE_KEY).catch(() => undefined);
      });
    } catch (error) {
      if (folderOperationRef.current === operation) {
        setFolderIssue(error instanceof Error ? error.message : '移除文件夹失败');
      }
    } finally {
      if (folderOperationRef.current === operation) setFolderBusy(false);
    }
  }

  async function clearCatalogRecords() {
    if (catalogResetRunning.current || !callbacksRef.current.isResetEligible() || folderBusy || referencePickerBusy.current) return;
    catalogResetRunning.current = true; catalogResetLock.current = true;
    setCatalogResetBusy(true); setCatalogResetMessage('正在清空媒体记录；视频文件不会删除…');
    catalogEpochRef.current += 1; folderOperationRef.current += 1; folderCancellationRef.current = null;
    setImportToast(null);
    callbacksRef.current.onCatalogResetStart();
    setFolderScanProgress(null);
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
    if (catalogResetRunning.current || !callbacksRef.current.isResetEligible() || folderBusy || referencePickerBusy.current) return;
    const confirmedEpoch = catalogEpochRef.current;
    Alert.alert(
      '清空媒体记录（保留视频）？',
      '不创建备份。将清空媒体库列表、单文件引用授权、文件夹来源与恢复副本、目录字幕确认及播放历史（并同步移除对应作品的本地 Bangumi 匹配记录，查询缓存与其余设置保留），不可撤销。Orvex 内已导入的视频及原始视频均不会删除。重新添加可能产生新记录，旧播放进度不会自动匹配。',
      [{text: '取消', style: 'cancel'}, {text: '清空记录', style: 'destructive', onPress: () => {if (confirmedEpoch === catalogEpochRef.current) {clearCatalogRecords();}}}],
    );
  }

  function confirmClearHistory() {
    if (!libraryReady || libraryRef.current.history.length === 0) return;
    Alert.alert(
      '清空播放记录？',
      '将移除播放历史列表与各视频已记录的观看进度，已导入的视频文件、文件夹与 Bangumi 资料均保留。',
      [
        {text: '取消', style: 'cancel'},
        {
          text: '清空',
          style: 'destructive',
          onPress: () => {
            applyHistoryMutation(prev => ({...prev, history: []}));
            callbacksRef.current.onHistoryCleared?.();
          },
        },
      ],
    );
  }

  return {
    library,
    setLibrary,
    folderIndex,
    referenceGrants,
    libraryMediaWithFolderGrants,
    joinedFolderEntries,
    availableLibraryMedia,
    importToast,
    expireImportToast,
    folderBusy,
    folderIssue,
    folderScanProgress,
    libraryReady,
    storageIssue,
    catalogResetBusy,
    catalogResetMessage,
    libraryRef,
    folderIndexRef,
    referenceGrantsRef,
    libraryReadyRef,
    catalogPublishing,
    referenceOpenSequence,
    catalogEpochRef,
    catalogResetLock,
    persistSnapshot,
    applyHistoryMutation,
    applyHistoryMutationRef,
    updateLibrary,
    serializeCatalog,
    pickVideoReference,
    scanFolderRoot,
    syncManagedDownloadsFolder,
    cancelFolderScan,
    addFolderRoot,
    reauthorizeFolderRoot,
    removeDeadReferenceMedia,
    removeFolderRoot,
    confirmCatalogReset,
    confirmClearHistory,
  };
}
