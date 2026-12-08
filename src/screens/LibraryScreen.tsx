import React, {useEffect, useMemo, useRef, useState} from 'react';
import {FlatList, Pressable, ScrollView, StyleSheet, Text, TextInput, View} from 'react-native';

import {type FolderEntryV1, type FolderRootV1, naturalCompare} from '../media/folderLibrary';
import {localMediaCaption} from '../media/displayFormat';
import {libraryFileTitle} from '../media/libraryFileTitle';
import {isCompletedPlayback, playbackProgressRatio, type ImportedMedia, type LibraryStateV1} from '../media/libraryState';
import {type LibrarySortField, sortLibraryMedia} from '../media/librarySort';
import {mediaForFolderEntry, uniqueCanonicalQueue} from '../media/referenceAccess';
import type {AnimeMetadataRecord} from '../metadata/animeModels';
import {
  allowedBangumiPosterUrl,
  type AnimeLibraryWork,
  filterAnimeLibraryMedia,
  getConfirmedAnimeSubject,
  sortAnimeLibraryWorks,
} from '../metadata/metadataLibrary';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {ThumbnailVisibilityItem, ThumbnailVisibilityViewport} from '../native/thumbnailVisibility';
import {formatBytes} from '../player/PlayerControlsChrome';
import {getOrvexTheme} from '../ui/designTokens';
import {libraryPosterGridMetrics, librarySearchMenuMinSize} from '../ui/libraryGeometry';
import {LibraryOptionsMenu} from '../ui/LibraryOptionsMenu';
import {MediaCover, SectionHeading} from '../ui/mediaComponents';
import {MediaRow} from '../ui/MediaRow';
import {styles} from '../ui/styles';
import {SurfaceCard} from '../ui/surfaces';
import {FilterChipV2, GroupedListV2, GroupedRowDivider, GroupedRowIcon, SegmentedControlV2} from '../ui/V2Chrome';
import type {EmbyJellyfinClient} from '../mediaServer/embyJellyfinClient';
import {
  isTreeMediaServerKind,
  type MediaServerConfig,
  type MediaServerRuntimeState,
  type RemoteLibraryView,
  type RemoteMediaItem,
} from '../mediaServer/mediaServerTypes';
import type {OpenListMediaClient} from '../mediaServer/openListMediaClient';
import {RemoteLibraryBrowser} from '../mediaServer/RemoteLibraryBrowser';
import {RemoteTreeBrowser} from '../mediaServer/RemoteTreeBrowser';
import type {ThunderClient} from '../mediaServer/thunderClient';
import type {WebdavClient} from '../mediaServer/webdavClient';

export type LibraryPageProps = {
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
  mediaServers?: MediaServerConfig[];
  mediaServerViewsById?: Record<string, RemoteLibraryView[]>;
  mediaServerRuntimeById?: Record<string, MediaServerRuntimeState>;
  mediaServerClient?: EmbyJellyfinClient;
  openListClient?: OpenListMediaClient;
  webdavClient?: WebdavClient;
  thunderClient?: ThunderClient;
  selectedRemoteServerId?: string | null;
  onSelectRemoteServerId?: (serverId: string | null) => void;
  onSelectRemoteItem?: (item: RemoteMediaItem) => void;
  onReauthorizeThunder?: (serverId: string) => Promise<void> | void;
  onPlayRemote?: (
    media: ImportedMedia,
    positionMs: number,
    queue?: ImportedMedia[],
    queueIndex?: number,
  ) => void;
  onOpenMediaServers?: () => void;
  folderContextRequest?: {rootId: string | null; seq: number} | null;
};

type LibraryListItem =
  | {kind: 'work'; work: AnimeLibraryWork}
  | {kind: 'media'; item: ImportedMedia};

export function LibraryPage({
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
  mediaServers = [],
  mediaServerViewsById = {},
  mediaServerRuntimeById = {},
  mediaServerClient,
  openListClient,
  webdavClient,
  thunderClient,
  selectedRemoteServerId = null,
  onSelectRemoteServerId,
  onSelectRemoteItem,
  onReauthorizeThunder,
  onPlayRemote,
  onOpenMediaServers,
  folderContextRequest = null,
}: LibraryPageProps) {
  const [browsingRootId, setBrowsingRootId] = useState<string | null>(null);
  const [browsingPath, setBrowsingPath] = useState('');
  const [folderTabActive, setFolderTabActive] = useState(false);
  const [librarySearchRowSize, setLibrarySearchRowSize] = useState(librarySearchMenuMinSize);
  const lastFolderSeqRef = useRef(0);
  useEffect(() => {
    if (!folderContextRequest || folderContextRequest.seq === lastFolderSeqRef.current) return;
    lastFolderSeqRef.current = folderContextRequest.seq;
    const rootId = folderContextRequest.rootId;
    if (rootId && folderRoots.some(root => root.id === rootId)) {
      setBrowsingRootId(rootId);
      setBrowsingPath('');
      setFolderTabActive(false);
    } else {
      setBrowsingRootId(null);
      setBrowsingPath('');
    }
  }, [folderContextRequest, folderRoots]);
  const theme = getOrvexTheme(dark);
  const historyById = useMemo(() => new Map(history.map(record => [record.mediaId, record])), [history]);
  const folderActionsRef = useRef({roots: folderRoots, busy: folderBusy, libraryReady, scan: onScanFolderRoot, reauthorize: onReauthorizeFolderRoot, remove: onRemoveFolderRoot});
  folderActionsRef.current = {roots: folderRoots, busy: folderBusy, libraryReady, scan: onScanFolderRoot, reauthorize: onReauthorizeFolderRoot, remove: onRemoveFolderRoot};
  const matchingMedia = useMemo(
    () => filterAnimeLibraryMedia(media, history, query, onlyUnplayed, metadataRecords),
    [media, history, query, onlyUnplayed, metadataRecords],
  );
  const filteredMedia = useMemo(
    () => (workView ? [] : sortLibraryMedia(matchingMedia, sortField, sortDescending)),
    [matchingMedia, workView, sortField, sortDescending],
  );
  const enabledRemoteServers = mediaServers.filter(server => server.enabled);
  const activeRemoteServer = selectedRemoteServerId
    ? enabledRemoteServers.find(server => server.id === selectedRemoteServerId) ?? null
    : null;
  const filteredWorks = useMemo(() => {
    if (!workView) return [];
    const matchingIds = new Set(matchingMedia.map(item => item.id));
    return sortAnimeLibraryWorks(
      works.filter(work => work.files.some(item => matchingIds.has(item.id))),
      sortField,
      sortDescending,
    );
  }, [matchingMedia, workView, works, sortField, sortDescending]);
  const resultCount = workView ? filteredWorks.length : filteredMedia.length;
  const {columns, gap, itemWidth} = libraryPosterGridMetrics(width);
  const activeBrowsingRoot = browsingRootId ? folderRoots.find(root => root.id === browsingRootId) ?? null : null;
  const showFolderTabContent = folderTabActive && !query.trim();
  const listItems: LibraryListItem[] = useMemo(() => {
    if (activeRemoteServer || showFolderTabContent) return [];
    return workView
      ? filteredWorks.map(work => ({kind: 'work', work}))
      : filteredMedia.map(item => ({kind: 'media', item}));
  }, [activeRemoteServer, showFolderTabContent, workView, filteredWorks, filteredMedia]);
  const listTestID =
    workView
      ? (compactLibrary ? 'library-work-list' : 'library-work-grid')
      : (compactLibrary ? 'library-media-list' : 'library-media-grid');

  return (
    <View style={styles.pageBody}>
      <View testID="library-search-options-row" style={styles.librarySearchOptionsRow}>
        <View
          testID="library-search-field"
          style={[styles.searchField, styles.librarySearchGrow, styles.librarySearchField, {backgroundColor: dark ? theme.surfaceSecondary : theme.fill}]}
          onLayout={event => {
            const height = event.nativeEvent.layout.height;
            if (Number.isFinite(height)) setLibrarySearchRowSize(Math.max(librarySearchMenuMinSize, height));
          }}
        >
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
            placeholder={activeRemoteServer ? `搜索 ${activeRemoteServer.name} 媒体` : '搜索作品或文件名'}
            placeholderTextColor={secondary}
            returnKeyType="search"
            style={[styles.searchInput, styles.librarySearchInput, {color: foreground}]}
          />
          {query.length > 0 ? (
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="清空搜索"
              onPress={() => onQueryChange('')}
            >
              <Text style={[styles.clearSearch, {color: accent}]}>清除</Text>
            </Pressable>
          ) : null}
        </View>

        <LibraryOptionsMenu
          dark={dark}
          foreground={foreground}
          secondary={secondary}
          accent={accent}
          size={librarySearchRowSize}
          libraryReady={libraryReady}
          hasMedia={media.length > 0}
          workView={workView}
          onWorkViewChange={next => {setFolderTabActive(false); onWorkViewChange(next);}}
          onlyUnplayed={onlyUnplayed}
          onOnlyUnplayedChange={onOnlyUnplayedChange}
          compactLibrary={compactLibrary}
          onCompactLibraryChange={onCompactLibraryChange}
          sortField={sortField}
          onSortFieldChange={onSortFieldChange}
          sortDescending={sortDescending}
          onSortDirectionChange={onSortDirectionChange}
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
          onRemoveFolder={(id: string) => {const current = folderActionsRef.current; const root = current.roots.find(item => item.id === id); if (root && current.libraryReady && !current.busy && current.remove) {if (browsingRootId === id) {setBrowsingRootId(null); setBrowsingPath('');} current.remove(root);}}}
        />
      </View>
      {enabledRemoteServers.length > 0 ? (
        <ScrollView
          horizontal
          showsHorizontalScrollIndicator={false}
          testID="library-source-pills"
          contentContainerStyle={remoteSourceStyles.row}
        >
          <FilterChipV2
            label="本地媒体"
            selected={!activeRemoteServer}
            dark={dark}
            onPress={() => onSelectRemoteServerId?.(null)}
          />
          {enabledRemoteServers.map(server => (
            <FilterChipV2
              key={server.id}
              label={server.name}
              selected={activeRemoteServer?.id === server.id}
              dark={dark}
              onPress={() => onSelectRemoteServerId?.(server.id)}
            />
          ))}
          {onOpenMediaServers ? (
            <FilterChipV2
              label="管理服务器"
              selected={false}
              dark={dark}
              onPress={onOpenMediaServers}
            />
          ) : null}
        </ScrollView>
      ) : null}
      {activeRemoteServer && isTreeMediaServerKind(activeRemoteServer.kind) && openListClient && webdavClient && onPlayRemote && (activeRemoteServer.kind !== 'thunder' || thunderClient) ? (
        <RemoteTreeBrowser
          server={activeRemoteServer}
          runtimeState={mediaServerRuntimeById[activeRemoteServer.id]}
          openListClient={openListClient}
          webdavClient={webdavClient}
          thunderClient={thunderClient}
          query={query}
          dark={dark}
          foreground={foreground}
          secondary={secondary}
          accent={accent}
          onPlayRemote={onPlayRemote}
          onReauthorizeThunder={
            activeRemoteServer.kind === 'thunder' && onReauthorizeThunder
              ? () => onReauthorizeThunder(activeRemoteServer.id)
              : undefined
          }
          onOpenServerSettings={() => onOpenMediaServers?.()}
        />
      ) : activeRemoteServer && mediaServerClient ? (
        <RemoteLibraryBrowser
          server={activeRemoteServer}
          views={mediaServerViewsById[activeRemoteServer.id] ?? []}
          runtimeState={mediaServerRuntimeById[activeRemoteServer.id]}
          client={mediaServerClient}
          query={query}
          width={width}
          dark={dark}
          foreground={foreground}
          secondary={secondary}
          accent={accent}
          onSelectItem={item => onSelectRemoteItem?.(item)}
          onOpenServerSettings={() => onOpenMediaServers?.()}
        />
      ) : (
        <>
          <View style={styles.libraryControlsRow}>
        <SegmentedControlV2
          options={[
            {value: 'works', label: '作品'},
            {value: 'folders', label: '文件夹'},
          ]}
          value={folderTabActive ? 'folders' : 'works'}
          dark={dark}
          onChange={next => {
            if (next === 'folders') {
              setFolderTabActive(true);
            } else {
              setFolderTabActive(false);
              onWorkViewChange(true);
            }
          }}
        />
        <FilterChipV2
          label="仅未看完"
          selected={onlyUnplayed}
          dark={dark}
          onPress={() => onOnlyUnplayedChange(!onlyUnplayed)}
        />
      </View>
      {onlyUnplayed || activeBrowsingRoot ? (
        <View testID="library-active-context-pill" style={remoteSourceStyles.contextRow}>
          {activeBrowsingRoot ? (
            <FilterChipV2
              testID="library-active-folder-pill"
              label={`文件夹：${activeBrowsingRoot.name}  ✕`}
              selected
              dark={dark}
              onPress={() => {setBrowsingRootId(null); setBrowsingPath('');}}
            />
          ) : null}
          {onlyUnplayed ? (
            <FilterChipV2
              testID="library-active-unplayed-pill"
              label="筛选：仅未看完  ✕"
              selected
              dark={dark}
              onPress={() => onOnlyUnplayedChange(false)}
            />
          ) : null}
        </View>
      ) : null}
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
        return (
          <View key={root.id} testID="library-active-folder-browser" style={[styles.folderLibraryPanel, dark ? styles.folderLibraryPanelDark : styles.folderLibraryPanelLight]}>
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
                      <Text numberOfLines={2} style={[styles.settingLabel, styles.folderEntryName, {color: entry.available ? foreground : secondary}]}>{entry.directory ? '▸ ' : '▶ '}{name}</Text>
                      <Text style={[styles.settingLabel, styles.folderEntrySize, {color: secondary}]}>{video ? (entry.available ? formatBytes(entry.size) : '不可用') : ''}</Text>
                    </Pressable>
                  );
                })}
            </View>
          </View>
        );
      })}

      {folderTabActive && !query.trim() ? (
        <>
          <SectionHeading
            title="本地文件夹"
            action={`${folderRoots.length} 个来源`}
            foreground={foreground}
            secondary={secondary}
          />
          {folderRoots.length > 0 ? (
            <GroupedListV2 dark={dark}>
              {folderRoots.map((root, index) => {
                const count = folderEntries.filter(entry => entry.rootId === root.id && !entry.directory).length;
                const issue = Boolean(root.issue);
                return (
                  <React.Fragment key={root.id}>
                    {index > 0 ? <GroupedRowDivider dark={dark} hasIcon /> : null}
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel={issue ? `重新授权文件夹 ${root.name}` : `浏览文件夹 ${root.name}`}
                      onPress={() => {
                        if (issue) {
                          onReauthorizeFolderRoot(root);
                        } else {
                          setBrowsingRootId(root.id);
                          setBrowsingPath('');
                        }
                      }}
                      style={styles.folderRootV2Row}
                    >
                      <GroupedRowIcon symbolName="folder" dark={dark} destructive={issue} />
                      <View style={styles.folderRootCopy}>
                        <Text numberOfLines={1} style={[styles.settingLabel, {color: foreground}]}>{root.name}</Text>
                        <Text numberOfLines={1} style={[styles.bodyText, {color: issue ? theme.danger : secondary}]}>
                          {issue ? root.issue : `${count} 个视频`}
                        </Text>
                      </View>
                      <Text style={[styles.bodyText, {color: issue ? theme.danger : secondary}]}>
                        {issue ? '重新授权' : '打开 ›'}
                      </Text>
                    </Pressable>
                  </React.Fragment>
                );
              })}
            </GroupedListV2>
          ) : (
            <SurfaceCard dark={dark} contentStyle={styles.emptyCard}>
              <Text style={[styles.cardTitle, styles.cardTitleCentered, {color: foreground}]}>尚未授权文件夹</Text>
              <Text style={[styles.bodyText, styles.centerText, {color: secondary}]}>点右上角＋导入文件夹，集中浏览目录与剧集。</Text>
            </SurfaceCard>
          )}
        </>
      ) : (
        <>
          <SectionHeading
            title={query.trim() || onlyUnplayed ? '当前结果' : workView ? '全部作品' : '全部视频'}
            action={libraryReady ? `${resultCount} ${workView ? '项' : '部'}` : '读取中'}
            foreground={foreground}
            secondary={secondary}
          />
          {resultCount > 0 ? (
            <ThumbnailVisibilityViewport testID={listTestID}>
              <FlatList
                key={compactLibrary ? 'list' : `grid-${columns}`}
                data={listItems}
                keyExtractor={entry => (entry.kind === 'work' ? `work:${entry.work.key}` : `media:${entry.item.id}`)}
                numColumns={compactLibrary ? 1 : columns}
                columnWrapperStyle={!compactLibrary && columns > 1 ? {gap} : undefined}
                contentContainerStyle={remoteSourceStyles.listContainer}
                scrollEnabled={false}
                initialNumToRender={24}
                maxToRenderPerBatch={24}
                windowSize={7}
                renderItem={({item: entry}) => {
                  if (entry.kind === 'work') {
                    const {work} = entry;
                    if (compactLibrary) {
                      return (
                        <ThumbnailVisibilityItem itemKey={work.representative.id}>
                          {thumbnailVisible => (
                            <MediaRow
                              media={work.representative}
                              dark={dark}
                              compactCover
                              thumbnailVisible={thumbnailVisible}
                              foreground={foreground}
                              secondary={secondary}
                              actionLabel={`打开作品 ${work.title}`}
                              titleOverride={work.title}
                              subtitle={work.episodeBased ? `${work.files.length} 集 · ${work.subject?.score?.toFixed(1) ? `${work.subject.score.toFixed(1)} 分 · ` : ''}最近添加 ${new Date(work.latestImportedAtMs).toLocaleDateString()}` : work.subject ? `Bangumi · ${work.subject.date || '日期未知'} · ${work.subject.score?.toFixed(1) ?? '评分未知'} · ${work.subject.platform || '类型未知'}` : `最近添加 ${new Date(work.latestImportedAtMs).toLocaleDateString()}`}
                              posterUri={allowedBangumiPosterUrl(work.subject?.posterUrl ?? null) ?? undefined}
                              defaultWorkCover={!work.subject}
                              workCoverKey={work.key}
                              metadataActionLabel="番剧资料"
                              onMetadataPress={() => onOpenMetadata(work.subject ? work.files : [work.representative])}
                              onPress={() => onOpenWork(work)}
                            />
                          )}
                        </ThumbnailVisibilityItem>
                      );
                    }
                    const item = work.representative;
                    const totalFraction = work.files.reduce((sum, file) => {
                      const rec = historyById.get(file.id);
                      return sum + (rec ? playbackProgressRatio(rec) : 0);
                    }, 0);
                    const workProgressRatio = work.files.length > 0 ? totalFraction / work.files.length : 0;
                    const completedFiles = work.files.filter(file => {
                      const rec = historyById.get(file.id);
                      return Boolean(rec && isCompletedPlayback(rec));
                    }).length;
                    const showProgressBar = workProgressRatio > 0.01 && completedFiles < work.files.length;
                    const subtitle = !work.subject
                      ? (work.episodeBased ? `${work.files.length} 集 · 未匹配` : '单文件 · 未匹配')
                      : completedFiles >= work.files.length && work.files.length > 0
                        ? '已看完'
                        : totalFraction > 0.01
                          ? `已看 ${completedFiles}/${work.files.length} 集`
                          : `${work.subject.date?.slice(0, 4) || 'Bangumi'} · ${work.files.length} 集`;
                    return (
                      <ThumbnailVisibilityItem style={{width: itemWidth}} itemKey={item.id}>
                        {thumbnailVisible => (
                          <Pressable
                            accessibilityRole="button"
                            accessibilityLabel={`打开作品 ${work.title}`}
                            accessibilityHint={`长按查看或更正 ${work.title} 番剧资料`}
                            delayLongPress={350}
                            onLongPress={() => onOpenMetadata(work.subject ? work.files : [item])}
                            onPress={() => onOpenWork(work)}
                            style={styles.thumbnailItemPressable}
                          >
                            <View style={styles.libraryPosterWrap}>
                              <MediaCover media={item} dark={dark} compact={false} poster posterWidth={itemWidth} showFilename={false} thumbnailVisible={thumbnailVisible} posterUri={allowedBangumiPosterUrl(work.subject?.posterUrl ?? null) ?? undefined} defaultWorkCover={!work.subject} workCoverKey={work.key} />
                              {showProgressBar ? (
                                <View style={styles.libraryPosterProgressWrap}>
                                  <View style={[styles.libraryPosterProgressFill, {width: `${Math.max(4, Math.min(100, Math.round(workProgressRatio * 100)))}%`}]} />
                                </View>
                              ) : null}
                              {!work.subject ? (
                                <View style={styles.libraryPosterBadge}>
                                  <Text style={styles.libraryPosterBadgeText}>未匹配</Text>
                                </View>
                              ) : null}
                            </View>
                            <Text numberOfLines={1} style={[styles.recentGridName, {color: foreground}]}>{work.title}</Text>
                            <Text numberOfLines={1} style={[styles.recentGridDate, {color: secondary}]}>{subtitle}</Text>
                          </Pressable>
                        )}
                      </ThumbnailVisibilityItem>
                    );
                  }
                  const {item} = entry;
                  const subject = getConfirmedAnimeSubject(item, metadataRecords);
                  if (compactLibrary) {
                    return (
                      <ThumbnailVisibilityItem itemKey={item.id}>
                        {thumbnailVisible => (
                          <MediaRow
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
                          />
                        )}
                      </ThumbnailVisibilityItem>
                    );
                  }
                  const title = libraryFileTitle(item, subject);
                  const rec = historyById.get(item.id);
                  const ratio = rec ? playbackProgressRatio(rec) : 0;
                  return (
                    <ThumbnailVisibilityItem style={{width: itemWidth}} itemKey={item.id}>
                      {thumbnailVisible => (
                        <Pressable
                          accessibilityRole="button"
                          accessibilityLabel={`播放 ${item.name}`}
                          accessibilityHint={`长按查看或更正 ${title} 番剧资料`}
                          delayLongPress={350}
                          onLongPress={() => onOpenMetadata([item])}
                          onPress={() => onPlayMedia(item)}
                          style={styles.thumbnailItemPressable}
                        >
                          <View style={styles.libraryPosterWrap}>
                            <MediaCover media={item} dark={dark} compact={false} poster posterWidth={itemWidth} showFilename={false} thumbnailVisible={thumbnailVisible} />
                            {ratio > 0.01 && ratio < 0.95 ? (
                              <View style={styles.libraryPosterProgressWrap}>
                                <View style={[styles.libraryPosterProgressFill, {width: `${Math.round(ratio * 100)}%`}]} />
                              </View>
                            ) : null}
                          </View>
                          <Text numberOfLines={1} style={[styles.recentGridName, {color: foreground}]}>{title}</Text>
                          <Text numberOfLines={1} style={[styles.recentGridDate, {color: secondary}]}>{subject ? `${subject.date?.slice(0, 4) || 'Bangumi'} · ${subject.platform || '动画'}` : localMediaCaption(item.name)}</Text>
                        </Pressable>
                      )}
                    </ThumbnailVisibilityItem>
                  );
                }}
              />
            </ThumbnailVisibilityViewport>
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
              <Text style={[styles.cardTitle, styles.cardTitleCentered, {color: foreground}]}>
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
              <Text style={[styles.bodyText, styles.centerText, {color: secondary}]}>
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
                <Text style={[styles.footnote, {color: secondary}]}>
                  点右上角＋导入视频或文件夹。视频保留在原位置。
                </Text>
              ) : null}
            </SurfaceCard>
          )}
        </>
      )}
        </>
      )}
    </View>
  );
}

const remoteSourceStyles = StyleSheet.create({
  row: {gap: 8, paddingVertical: 2},
  contextRow: {flexDirection: 'row', flexWrap: 'wrap', gap: 8},
  listContainer: {gap: 12},
});
