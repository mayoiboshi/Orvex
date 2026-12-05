import {useEffect, useMemo, useRef, useState} from 'react';
import {Alert} from 'react-native';

import type {ImportedMedia} from '../media/libraryState';
import {MetadataController, type MetadataControllerSnapshot} from '../metadata/metadataController';
import {buildAnimeLibraryWorks} from '../metadata/metadataLibrary';
import {
  defaultMetadataProviderSettings,
  loadMetadataProviderSettings,
  subscribeMetadataProviderSettings,
  summarizeMetadataProviderSettings,
  type MetadataProviderSettingsV1,
} from '../metadata/metadataProviderStore';

export function useMetadataCatalog(
  libraryReady: boolean,
  libraryMedia: ImportedMedia[],
  availableLibraryMedia: ImportedMedia[],
) {
  const [selectedWorkKey, setSelectedWorkKey] = useState<string | null>(null);
  const [metadataController] = useState(() => new MetadataController());
  const [metadataSnapshot, setMetadataSnapshot] = useState<MetadataControllerSnapshot>(() => metadataController.getSnapshot());
  const [metadataReady, setMetadataReady] = useState(false);
  const [metadataInitError, setMetadataInitError] = useState('');
  const [metadataInitAttempt, setMetadataInitAttempt] = useState(0);
  const [metadataTarget, setMetadataTarget] = useState<ImportedMedia[] | null>(null);
  const [providerModalVisible, setProviderModalVisible] = useState(false);
  const [providerSettings, setProviderSettings] = useState<MetadataProviderSettingsV1>(
    defaultMetadataProviderSettings,
  );
  const metadataInitializedRef = useRef(false);
  const metadataInitPromiseRef = useRef<Promise<void> | null>(null);

  useEffect(() => {
    let active = true;
    loadMetadataProviderSettings()
      .then(loaded => {
        if (active) setProviderSettings(loaded);
      })
      .catch(() => undefined);
    const unsubscribe = subscribeMetadataProviderSettings(next => {
      if (active) setProviderSettings(next);
    });
    return () => {
      active = false;
      unsubscribe();
    };
  }, []);

  const providerSummary = useMemo(
    () => summarizeMetadataProviderSettings(providerSettings),
    [providerSettings],
  );

  const currentWorks = useMemo(
    () => buildAnimeLibraryWorks(availableLibraryMedia, metadataSnapshot.state.records, {groupLocalEpisodes: true}),
    [availableLibraryMedia, metadataSnapshot.state.records],
  );
  const selectedWork = selectedWorkKey
    ? currentWorks.find(work => work.key === selectedWorkKey) ?? null
    : null;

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

  const latestMediaRef = useRef(libraryMedia);
  latestMediaRef.current = libraryMedia;
  const mountedRef = useRef(true);

  useEffect(() => {
    mountedRef.current = true;
    return () => {
      mountedRef.current = false;
    };
  }, []);

  useEffect(() => {
    if (!libraryReady || metadataInitializedRef.current) return;
    metadataInitializedRef.current = true;
    metadataInitPromiseRef.current = metadataController.initialize(latestMediaRef.current)
      .then(() => {
        if (!mountedRef.current) return;
        setMetadataReady(true);
        setMetadataInitError('');
        metadataController.updateMedia(latestMediaRef.current).catch(() => undefined);
      })
      .catch(error => {
        metadataInitializedRef.current = false;
        metadataInitPromiseRef.current = null;
        if (!mountedRef.current) return;
        setMetadataInitError(error instanceof Error ? error.message : '本地资料读取失败。');
      });
  }, [libraryReady, metadataController, metadataInitAttempt]);

  useEffect(() => {
    if (!libraryReady || !metadataReady) return;
    metadataInitPromiseRef.current?.then(() => {
      if (mountedRef.current) metadataController.updateMedia(libraryMedia).catch(() => undefined);
    }).catch(() => undefined);
  }, [libraryReady, libraryMedia, metadataReady, metadataController]);

  function openMetadata(media: ImportedMedia[]) {
    if (!metadataReady) {
      Alert.alert('资料暂不可用', metadataInitError || '本地 Bangumi 资料初始化完成后即可查看或更正。');
      return;
    }
    setMetadataTarget(media);
  }

  return {
    metadataController,
    metadataSnapshot,
    metadataReady,
    metadataInitError,
    setMetadataInitAttempt,
    metadataTarget,
    setMetadataTarget,
    providerModalVisible,
    setProviderModalVisible,
    providerSummary,
    selectedWorkKey,
    setSelectedWorkKey,
    currentWorks,
    selectedWork,
    openMetadata,
  };
}
