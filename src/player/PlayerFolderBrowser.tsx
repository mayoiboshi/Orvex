import React, {useMemo, useState} from 'react';
import {Pressable, StyleSheet, Text, TextInput, View} from 'react-native';

import {parseAnimeFilename} from '../media/animeFilename';
import {formatTime} from '../media/displayFormat';
import {type FolderEntryV1, type FolderRootV1, naturalCompare} from '../media/folderLibrary';
import type {ImportedMedia, LibraryStateV1} from '../media/libraryState';
import {playbackHistoryCaption} from '../media/playbackDisplay';
import {createPlayerBrowserPredicate, playerBrowserMediaTitle} from '../media/playerBrowserFilter';
import {allocateProjectionInstance} from '../media/projectionRevision';
import {mediaForFolderEntry, uniqueCanonicalQueue} from '../media/referenceAccess';
import type {AnimeMetadataRecord} from '../metadata/animeModels';
import {buildAnimeLibraryWorks} from '../metadata/metadataLibrary';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {OrvexThumbnail} from '../native/OrvexThumbnail';
import {ThumbnailVisibilityItem, ThumbnailVisibilityViewport} from '../native/thumbnailVisibility';
import {getOrvexTheme} from '../ui/designTokens';
import {styles} from '../ui/styles';
import {formatBytes} from './PlayerControlsChrome';
import type {PlayerPlaybackRequest} from './playerTypes';

export function PlayerFolderBrowser({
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
  request: Pick<PlayerPlaybackRequest, 'media' | 'sessionId' | 'queue' | 'queueIndex' | 'queueKind'>;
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
  const theme = getOrvexTheme(dark);
  const controlFill = dark ? theme.surfaceSecondary : theme.fill;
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
        <View testID="player-browser-search-field" style={[styles.playerBrowserControl, styles.playerBrowserSearch, {backgroundColor: controlFill}]}>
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
          style={[styles.playerBrowserControl, styles.playerBrowserFilter, {backgroundColor: onlyUnplayed ? theme.accentSoft : controlFill}]}>
          <Text style={[styles.unplayedFilterLabel, styles.playerBrowserFilterLabel, {color: onlyUnplayed ? accent : foreground}]}>仅未播放</Text>
          <OrvexSymbol accessibilityElementsHidden importantForAccessibility="no"
            symbolName={onlyUnplayed ? 'checkmark.circle.fill' : 'circle'} pointSize={16} weight={1}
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
