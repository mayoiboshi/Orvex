import React, {useMemo} from 'react';
import {Image, Pressable, ScrollView, StyleSheet, Text, View} from 'react-native';
import {getOrvexTheme} from '../ui/designTokens';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {ThumbnailVisibilityItem, ThumbnailVisibilityViewport} from '../native/thumbnailVisibility';
import {animeDisplayTitle, parseAnimeFilename} from '../media/animeFilename';
import {type ImportedMedia, type LibraryStateV1} from '../media/libraryState';
import type {FolderEntryV1, FolderRootV1} from '../media/folderLibrary';
import {buildHomeViewModel, type HomeViewModel} from './homeViewModel';
import type {AnimeMetadataRecord} from '../metadata/animeModels';
import {getConfirmedAnimeSubject} from '../metadata/metadataLibrary';
import {formatTime, localMediaCaption} from '../media/displayFormat';
import {MediaCover, PrimaryButton, SectionHeading} from '../ui/mediaComponents';
import {GroupedListV2, GroupedRowDivider, GroupedRowIcon} from '../ui/V2Chrome';
import {styles} from '../ui/styles';
import {homeStyles} from './homeStyles';
import {HomeCustomizationSheet} from './HomeCustomizationSheet';
import {projectHomeModules} from '../homepage/homeModules';
import {useHomeModulePreferences} from '../homepage/homeModulePreferences';
import {
  isTreeMediaServerKind,
  type MediaServerConfig,
  type MediaServerKind,
  type MediaServerRuntimeState,
  type RemoteMediaItem,
} from '../mediaServer/mediaServerTypes';

const REMOTE_KIND_LABELS: Record<MediaServerKind, string> = {
  emby: 'Emby',
  jellyfin: 'Jellyfin',
  openlist: 'OpenList',
  webdav: 'WebDAV',
  thunder: '迅雷云盘',
};

export function homePlaybackCaption(name: string, positionMs: number, durationMs: number): string {
  const parsed = parseAnimeFilename(name);
  const episode = parsed.episode !== undefined ? `第 ${parsed.episode} 集` : '';
  const remaining = Number.isFinite(positionMs) && Number.isFinite(durationMs) && durationMs > 0
    ? `还剩 ${formatTime(Math.max(0, durationMs - positionMs))}` : '';
  return [episode, remaining].filter(Boolean).join(' · ');
}

/** Display-only hierarchy. Keep original media identity and episode-aware accessibility labels. */
export function homeContinueTitle(media: ImportedMedia, records: Record<string, AnimeMetadataRecord>): string {
  const subject = getConfirmedAnimeSubject(media, records);
  const confirmed = subject?.nameCn.trim() || subject?.name.trim();
  if (confirmed) return confirmed;
  // Reuse the existing conservative filename parser, not new title-stripping heuristics.
  return parseAnimeFilename(media.name).title || animeDisplayTitle(media.name);
}
export function homeWatchedCaption(positionMs: number, durationMs: number): string {
  if (!Number.isFinite(positionMs) || !Number.isFinite(durationMs) || positionMs < 0 || durationMs <= 0) return '';
  return `已观看 ${formatTime(Math.min(positionMs, durationMs))} · 剩余 ${formatTime(Math.max(0, durationMs - positionMs))}`;
}

export type HomeLibraryLaunchContext = {
  folderRootId?: string;
  onlyUnplayed?: boolean;
};

export type HomePageProps = {
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  wide: boolean;
  recentCardWidth: number;
  recentGridGap: number;
  onOpenPlayer: () => void;
  onOpenLibrary: (context?: HomeLibraryLaunchContext) => void;
  onOpenHistory: () => void;
  history: LibraryStateV1['history'];
  media: ImportedMedia[];
  libraryReady: boolean;
  showContinue: boolean;
  onResume: (media: ImportedMedia) => void;
  onPlayMedia: (media: ImportedMedia, queue?: ImportedMedia[], queueIndex?: number) => void;
  metadataRecords: Record<string, AnimeMetadataRecord>;
  onOpenAnimeWork: (workKey: string) => void;
  onOpenMetadata: (media: ImportedMedia[]) => void;
  storageIssue: string;
  viewModel?: HomeViewModel;
  folderRoots?: FolderRootV1[];
  folderEntries?: FolderEntryV1[];
  onReauthorizeFolderRoot?: (root: FolderRootV1) => void;
  mediaServerCount?: number;
  mediaServers?: MediaServerConfig[];
  mediaServerRuntimeById?: Record<string, MediaServerRuntimeState>;
  remoteResumeItems?: RemoteMediaItem[];
  onSelectRemoteItem?: (item: RemoteMediaItem) => void;
  onResumeRemoteItem?: (item: RemoteMediaItem) => void;
  onOpenRemoteServerInLibrary?: (serverId: string) => void;
  onOpenMediaServers?: () => void;
  customizeVisible?: boolean;
  onCloseCustomize?: () => void;
  modulePreferences?: ReturnType<typeof useHomeModulePreferences>;
};

export function HomePage(props: HomePageProps) {
  if (props.modulePreferences) {
    return <HomePageContent {...props} preferences={props.modulePreferences} />;
  }
  return <HomePageWithPreferences {...props} />;
}

function HomePageWithPreferences(props: HomePageProps) {
  const preferences = useHomeModulePreferences();
  return <HomePageContent {...props} preferences={preferences} />;
}

function HomePageContent({
  dark,
  foreground,
  secondary,
  accent,
  wide,
  onOpenPlayer,
  onOpenLibrary,
  history,
  media,
  libraryReady,
  showContinue,
  onResume,
  onPlayMedia,
  metadataRecords,
  onOpenAnimeWork,
  onOpenMetadata,
  storageIssue,
  viewModel,
  folderRoots = [],
  folderEntries = [],
  onReauthorizeFolderRoot,
  mediaServerCount = 0,
  mediaServers = [],
  mediaServerRuntimeById = {},
  remoteResumeItems = [],
  onSelectRemoteItem,
  onResumeRemoteItem,
  onOpenRemoteServerInLibrary,
  onOpenMediaServers,
  customizeVisible = false,
  onCloseCustomize = () => {},
  preferences,
}: HomePageProps & {preferences: ReturnType<typeof useHomeModulePreferences>}) {
  const theme = getOrvexTheme(dark);
  const surfaceColor = theme.surface;
  const heroColor = theme.heroFallback;
  const continueCardWidth = wide ? 240 : 168;
  const posterCardWidth = wide ? 150 : 116;
  const model = useMemo(() => viewModel ?? buildHomeViewModel(media, history, metadataRecords, showContinue), [viewModel, media, history, metadataRecords, showContinue]);
  const resumeRecord = model.featured?.record;
  const resumeMedia = model.featured?.media;
  const resumeEpisode = resumeMedia ? parseAnimeFilename(resumeMedia.name).episode : undefined;
  const recentHistory = model.compactContinues;
  const sections = useMemo(
    () => projectHomeModules(media, history, metadataRecords, preferences.modules, 8, {groupLocalEpisodes: true}),
    [media, history, metadataRecords, preferences.modules],
  );
  const status = !libraryReady ? 'loading' : storageIssue ? 'error' : model.fileCount === 0 ? 'empty' : 'ready';
  const heroTitle = status === 'loading' ? '正在读取媒体库…' : status === 'error' ? '媒体库需要注意' : status === 'empty' ? '从这里开始观看' : '选择一部开始观看';
  const heroRatioPct = resumeRecord && resumeRecord.durationMs > 0
    ? Math.max(0, Math.min(100, Math.round(resumeRecord.positionMs / resumeRecord.durationMs * 100)))
    : 0;

  return (
    <View style={[styles.pageBody, wide && styles.pageBodyHomeWide]}>
      {storageIssue ? <View accessibilityRole="alert" testID="home-storage-issue" style={[homeStyles.libraryCard, {backgroundColor: surfaceColor}]}>
        <Text style={[styles.cardTitleSmall, {color: foreground}]}>媒体库提示</Text>
        <Text style={[styles.bodyText, {color: secondary}]}>{storageIssue}</Text>
      </View> : null}
      <ThumbnailVisibilityViewport style={homeStyles.resumeSection}>
        <View testID="home-hero" style={[homeStyles.hero, wide && homeStyles.heroWide, !resumeMedia && homeStyles.heroEmpty, !resumeMedia && wide && homeStyles.heroEmptyWide, {backgroundColor: resumeMedia ? heroColor : surfaceColor}]}>
          {resumeMedia ? (
            <ThumbnailVisibilityItem itemKey={resumeMedia.id} style={StyleSheet.absoluteFill}>
              {thumbnailVisible => <MediaCover media={resumeMedia} dark={dark} compact={false} backdrop showFilename={false} thumbnailVisible={thumbnailVisible} />}
            </ThumbnailVisibilityItem>
          ) : null}
          {resumeMedia ? <View testID="home-hero-gradient" pointerEvents="none" accessible={false} accessibilityElementsHidden style={[StyleSheet.absoluteFill, homeStyles.heroGradient]} /> : null}
          {resumeMedia ? <View style={homeStyles.heroBadge}><Text style={homeStyles.heroBadgeText}>上次观看</Text></View> : null}
          <View style={[homeStyles.heroContent, !resumeMedia && homeStyles.emptyContent]}>
            <Text accessibilityLabel={resumeMedia?.name} testID="home-hero-title" numberOfLines={2} style={[homeStyles.heroTitle, resumeMedia ? homeStyles.heroForeground : {color: foreground}]}>
              {resumeMedia ? homeContinueTitle(resumeMedia, metadataRecords) : heroTitle}
            </Text>
            {resumeMedia && resumeEpisode !== undefined ? <Text testID="home-hero-episode" style={[styles.bodyText, homeStyles.heroSecondary]}>第 {resumeEpisode} 集</Text> : null}
            <Text testID="home-hero-timing" style={[styles.bodyText, resumeMedia ? homeStyles.heroSecondary : {color: secondary}]}>
              {resumeRecord && resumeMedia ? homeWatchedCaption(resumeRecord.positionMs, resumeRecord.durationMs) : status === 'loading' ? '请稍候，正在读取本机记录。' : status === 'error' ? '请查看上方提示；已有记录不会因此被清除。' : model.fileCount > 0 ? '在媒体库选择视频，或继续添加新内容。' : '添加本地视频，字幕与观看进度会留在这里。'}
            </Text>
            <View testID="home-hero-cta" style={homeStyles.heroPlayRow}>
              {libraryReady ? (
                <PrimaryButton
                  label={resumeMedia ? '继续播放' : status === 'empty' ? '导入视频' : '查看媒体库'}
                  symbolName={resumeMedia ? 'play.fill' : status === 'empty' ? 'plus' : 'rectangle.stack'}
                  accent={theme.accent}
                  labelColor={theme.onAccent}
                  onPress={() => resumeMedia ? onResume(resumeMedia) : status === 'empty' ? onOpenPlayer() : onOpenLibrary()}
                />
              ) : null}
              {resumeRecord && resumeMedia ? (
                <View testID="home-hero-progress" style={homeStyles.heroProgress}>
                  <View style={[homeStyles.heroProgressFill, {width: `${heroRatioPct}%`}]} />
                </View>
              ) : null}
            </View>
          </View>
        </View>
        {recentHistory.length > 0 ? (
          <ThumbnailVisibilityViewport
            horizontal
            showsHorizontalScrollIndicator={false}
            testID="home-continue-cards"
            style={[homeStyles.continueViewport, wide && homeStyles.continueViewportWide]}
            contentContainerStyle={[homeStyles.continueRailContent, wide && homeStyles.continueRailContentWide]}
          >
            {recentHistory.map(({media: item, record}) => {
              const itemPct = record.durationMs > 0
                ? Math.max(0, Math.min(100, Math.round(record.positionMs / record.durationMs * 100)))
                : 0;
              return (
                <ThumbnailVisibilityItem key={item.id} itemKey={item.id} style={{width: continueCardWidth}}>
                  {thumbnailVisible => (
                    <Pressable accessibilityRole="button" accessibilityLabel={`继续播放 ${item.name}`} onPress={() => onResume(item)} style={homeStyles.resumeCard}>
                      <View style={homeStyles.resumeArtwork}>
                        <MediaCover media={item} dark={dark} compact={false} backdrop showFilename={false} thumbnailVisible={thumbnailVisible} />
                        <View style={homeStyles.resumeThumbProgress}>
                          <View style={[homeStyles.resumeThumbProgressFill, {width: `${itemPct}%`}]} />
                        </View>
                      </View>
                      <View style={homeStyles.resumeCopy}>
                        <Text numberOfLines={1} style={[homeStyles.resumeTitle, {color: foreground}]}>{homeContinueTitle(item, metadataRecords)}</Text>
                        <Text numberOfLines={1} style={[styles.bodyText, {color: secondary}]}>{homePlaybackCaption(item.name, record.positionMs, record.durationMs)}</Text>
                      </View>
                    </Pressable>
                  )}
                </ThumbnailVisibilityItem>
              );
            })}
          </ThumbnailVisibilityViewport>
        ) : null}
      </ThumbnailVisibilityViewport>

      {showContinue && remoteResumeItems.length > 0 ? (
        <View testID="home-remote-continue-section">
          <SectionHeading
            title="远程服务器续播"
            action="媒体库  ›"
            compactHome
            foreground={foreground}
            secondary={secondary}
            accent={accent}
            onAction={() => {
              const firstServerId = remoteResumeItems[0]?.serverId;
              if (firstServerId && onOpenRemoteServerInLibrary) onOpenRemoteServerInLibrary(firstServerId);
              else onOpenLibrary();
            }}
          />
          <ScrollView
            horizontal
            showsHorizontalScrollIndicator={false}
            testID="home-remote-continue-cards"
            style={[homeStyles.continueViewport, wide && homeStyles.continueViewportWide]}
            contentContainerStyle={[homeStyles.continueRailContent, wide && homeStyles.continueRailContentWide]}
          >
            {remoteResumeItems.map(item => {
              const itemPct =
                item.durationMs > 0 && item.positionMs > 0
                  ? Math.max(0, Math.min(100, Math.round((item.positionMs / item.durationMs) * 100)))
                  : 0;
              const coverUri = item.backdropUrl ?? item.posterUrl;
              const remaining =
                item.durationMs > 0
                  ? `还剩 ${formatTime(Math.max(0, item.durationMs - item.positionMs))}`
                  : '';
              const caption = [
                item.episodeNumber !== undefined ? `第 ${item.episodeNumber} 集` : item.serverName,
                remaining,
              ]
                .filter(Boolean)
                .join(' · ');
              return (
                <Pressable
                  key={item.compositeId}
                  accessibilityRole="button"
                  accessibilityLabel={`继续播放远程作品 ${item.seriesName || item.name}`}
                  onPress={() => {
                    if (isTreeMediaServerKind(item.kind) && onResumeRemoteItem) {
                      onResumeRemoteItem(item);
                    } else {
                      onSelectRemoteItem?.(item);
                    }
                  }}
                  style={[homeStyles.resumeCard, {width: continueCardWidth}]}
                >
                  <View style={[homeStyles.resumeArtwork, homeStyles.remoteArtworkBg]}>
                    {coverUri ? (
                      <Image source={{uri: coverUri}} style={homeStyles.remoteArtworkImg} />
                    ) : null}
                    <View style={homeStyles.posterBadge}>
                      <Text style={homeStyles.posterBadgeText}>
                        {REMOTE_KIND_LABELS[item.kind]}
                      </Text>
                    </View>
                    {itemPct > 0 ? (
                      <View style={homeStyles.resumeThumbProgress}>
                        <View style={[homeStyles.resumeThumbProgressFill, {width: `${itemPct}%`}]} />
                      </View>
                    ) : null}
                  </View>
                  <View style={homeStyles.resumeCopy}>
                    <Text numberOfLines={1} style={[homeStyles.resumeTitle, {color: foreground}]}>
                      {item.seriesName || item.name}
                    </Text>
                    <Text numberOfLines={1} style={[styles.bodyText, {color: secondary}]}>
                      {caption}
                    </Text>
                  </View>
                </Pressable>
              );
            })}
          </ScrollView>
        </View>
      ) : null}

      {preferences.error ? <View accessibilityRole="alert"><Text style={[styles.bodyText, {color: secondary}]}>{preferences.error}</Text></View> : null}
      {model.fileCount > 0 ? sections.filter(section => section.module.visible).map(({module, items: recentWorks, total}) => (
        <View key={module.id} testID={`home-section-${module.id}`}>
          <SectionHeading
            title={module.name}
            action={`${total} 部  ›`}
            compactHome
            foreground={foreground}
            secondary={secondary}
            accent={accent}
            onAction={() => onOpenLibrary(module.kind === 'unwatched' ? {onlyUnplayed: true} : undefined)}
          />
          {module.kind === 'unwatched' ? <Text style={[styles.bodyText, {color: secondary}]}>已添加但未开始</Text> : null}
          {module.kind === 'smart' ? <Text style={[styles.bodyText, {color: secondary}]}>包含符合条件的视频</Text> : null}
          {recentWorks.length === 0 ? <Text testID={`home-section-empty-${module.id}`} style={[styles.bodyText, {color: secondary}]}>{!libraryReady ? '正在读取媒体…' : module.kind === 'rated' ? '暂无有评分的作品' : '暂无符合条件的内容'}</Text> : null}
          <ThumbnailVisibilityViewport
            horizontal
            showsHorizontalScrollIndicator={false}
            testID={module.kind === 'added' ? 'home-recent-grid' : `home-grid-${module.id}`}
            style={[homeStyles.continueViewport, wide && homeStyles.continueViewportWide]}
            contentContainerStyle={[homeStyles.posterRailContent, wide && homeStyles.posterRailContentWide]}
          >
            {recentWorks.map(work => (
              <ThumbnailVisibilityItem
                key={work.key}
                itemKey={work.representative.id}
                style={{width: posterCardWidth}}
              >
                {thumbnailVisible => (
                  <View style={styles.homeRecentItem}>
                    {(() => {
                      const isGroupedWork = work.kind === 'bangumi' || work.kind === 'local' || Boolean(work.subject);
                      const targetFiles = isGroupedWork ? work.files : [work.representative];
                      return (
                        <Pressable
                          accessibilityRole="button"
                          accessibilityLabel={isGroupedWork ? `打开作品 ${work.title}` : `播放 ${work.representative.name}`}
                          accessibilityHint={`长按查看或更正 ${work.title} 番剧资料`}
                          accessibilityActions={[{name: 'metadata', label: `查看或更正 ${work.title} 番剧资料`}]}
                          onAccessibilityAction={event => {
                            if (event.nativeEvent.actionName === 'metadata') {
                              onOpenMetadata(targetFiles);
                            }
                          }}
                          delayLongPress={350}
                          onLongPress={() => onOpenMetadata(targetFiles)}
                          onPress={() => isGroupedWork ? onOpenAnimeWork(work.key) : onPlayMedia(work.representative)}
                          style={styles.thumbnailItemPressable}
                        >
                          <View>
                            {work.subject ? (
                              <MediaCover media={work.representative} dark={dark} compact={false} poster posterWidth={posterCardWidth} thumbnailVisible={thumbnailVisible} posterUri={work.posterUrl ?? undefined} showFilename={false} />
                            ) : (
                              <MediaCover media={work.representative} dark={dark} compact={false} poster posterWidth={posterCardWidth} thumbnailVisible={thumbnailVisible} showFilename={false} />
                            )}
                            {work.subject ? (
                              <View style={homeStyles.posterBadge}>
                                <Text style={homeStyles.posterBadgeText}>{work.subject.platform || 'TV'}</Text>
                              </View>
                            ) : null}
                          </View>
                          <Text numberOfLines={1} style={[styles.recentGridName, {color: foreground}]}>{work.title}</Text>
                          <Text numberOfLines={1} style={[styles.recentGridDate, {color: secondary}]}>
                            {work.subject
                              ? `${work.subject.totalEpisodes ? `${work.subject.totalEpisodes} 集` : work.subject.date?.slice(0, 4) || 'Bangumi'}${Number.isFinite(work.subject.score) && (work.subject.score ?? 0) > 0 && (work.subject.score ?? 0) <= 10 ? ` · ★ ${work.subject.score!.toFixed(1)}` : ''}`
                              : work.kind === 'local'
                                ? `${work.files.length} 集 · 未匹配`
                                : localMediaCaption(work.representative.name)}
                          </Text>
                        </Pressable>
                      );
                    })()}
                  </View>
                )}
              </ThumbnailVisibilityItem>
            ))}
          </ThumbnailVisibilityViewport>
        </View>
      )) : null}

      <SectionHeading
        title="媒体来源"
        action="管理  ›"
        compactHome
        foreground={foreground}
        secondary={secondary}
        accent={accent}
        onAction={onOpenLibrary}
      />
      <GroupedListV2 dark={dark}>
        {folderRoots.length > 0 ? (
          folderRoots.map((root, index) => {
            const issue = Boolean(root.issue);
            const count = folderEntries.filter(entry => entry.rootId === root.id && !entry.directory).length;
            return (
              <React.Fragment key={root.id}>
                {index > 0 ? <GroupedRowDivider dark={dark} hasIcon /> : null}
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel={issue ? `重新授权文件夹 ${root.name}` : `打开文件夹 ${root.name}`}
                  onPress={() => (issue && onReauthorizeFolderRoot ? onReauthorizeFolderRoot(root) : onOpenLibrary({folderRootId: root.id}))}
                  style={homeStyles.sourceRow}
                >
                  <GroupedRowIcon symbolName="folder" dark={dark} destructive={issue} />
                  <View style={homeStyles.sourceCopy}>
                    <Text numberOfLines={1} style={[homeStyles.sourceTitle, {color: foreground}]}>{root.name}</Text>
                    <Text numberOfLines={1} style={[homeStyles.sourceSubtitle, {color: issue ? theme.danger : secondary}]}>
                      {issue ? root.issue : '已授权本地文件夹'}
                    </Text>
                  </View>
                  <View style={homeStyles.sourceRight}>
                    <Text style={[homeStyles.sourceCount, {color: issue ? theme.danger : secondary}]}>
                      {issue ? '重新授权' : `${count} 个`}
                    </Text>
                    <OrvexSymbol
                      accessibilityElementsHidden
                      importantForAccessibility="no"
                      symbolName="chevron.right"
                      pointSize={13}
                      weight={2}
                      tintHex={theme.labelTertiary}
                      style={homeStyles.sourceChevron}
                    />
                  </View>
                </Pressable>
              </React.Fragment>
            );
          })
        ) : (
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="打开本地媒体库"
            onPress={() => onOpenLibrary()}
            style={homeStyles.sourceRow}
          >
            <GroupedRowIcon symbolName="rectangle.stack" dark={dark} />
            <View style={homeStyles.sourceCopy}>
              <Text numberOfLines={1} style={[homeStyles.sourceTitle, {color: foreground}]}>本地视频</Text>
              <Text numberOfLines={1} style={[homeStyles.sourceSubtitle, {color: secondary}]}>
                {libraryReady ? `${model.workCount} 部作品 · ${model.fileCount} 个文件` : '正在读取媒体库…'}
              </Text>
            </View>
            <View style={homeStyles.sourceRight}>
              <Text style={[homeStyles.sourceCount, {color: secondary}]}>{`${model.fileCount} 个`}</Text>
              <OrvexSymbol
                accessibilityElementsHidden
                importantForAccessibility="no"
                symbolName="chevron.right"
                pointSize={13}
                weight={2}
                tintHex={theme.labelTertiary}
                style={homeStyles.sourceChevron}
              />
            </View>
          </Pressable>
        )}
        {mediaServers.map(server => {
          const runtime = mediaServerRuntimeById[server.id];
          const unauthorized = runtime?.status === 'unauthorized';
          const offline = runtime?.status === 'offline';
          const statusSub = !server.enabled
            ? '已停用'
            : runtime?.status === 'syncing'
              ? '正在同步媒体库…'
              : unauthorized
                ? '认证已失效 · 点击重连'
                : offline
                  ? runtime.error || '服务器离线'
                  : `在线 · ${REMOTE_KIND_LABELS[server.kind]}`;
          const rightText = !server.enabled
            ? '已停用'
            : unauthorized
              ? '需重新登录'
              : offline
                ? '离线'
                : '浏览';
          return (
            <React.Fragment key={server.id}>
              <GroupedRowDivider dark={dark} hasIcon />
              <Pressable
                accessibilityRole="button"
                accessibilityLabel={`打开媒体服务器 ${server.name}`}
                onPress={() => {
                  if (!server.enabled || unauthorized || offline) {
                    onOpenMediaServers?.();
                  } else if (onOpenRemoteServerInLibrary) {
                    onOpenRemoteServerInLibrary(server.id);
                  } else {
                    onOpenMediaServers?.();
                  }
                }}
                style={homeStyles.sourceRow}
              >
                <GroupedRowIcon
                  symbolName="rectangle.stack"
                  dark={dark}
                  destructive={unauthorized || offline}
                />
                <View style={homeStyles.sourceCopy}>
                  <Text numberOfLines={1} style={[homeStyles.sourceTitle, {color: foreground}]}>
                    {server.name}
                  </Text>
                  <Text
                    numberOfLines={1}
                    style={[
                      homeStyles.sourceSubtitle,
                      {color: unauthorized || offline ? theme.danger : secondary},
                    ]}
                  >
                    {statusSub}
                  </Text>
                </View>
                <View style={homeStyles.sourceRight}>
                  <Text
                    style={[
                      homeStyles.sourceCount,
                      {color: unauthorized || offline ? theme.danger : secondary},
                    ]}
                  >
                    {rightText}
                  </Text>
                  <OrvexSymbol
                    accessibilityElementsHidden
                    importantForAccessibility="no"
                    symbolName="chevron.right"
                    pointSize={13}
                    weight={2}
                    tintHex={theme.labelTertiary}
                    style={homeStyles.sourceChevron}
                  />
                </View>
              </Pressable>
            </React.Fragment>
          );
        })}
        {onOpenMediaServers ? (
          <>
            <GroupedRowDivider dark={dark} hasIcon />
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="管理 Emby 与 Jellyfin 媒体服务器"
              onPress={onOpenMediaServers}
              style={homeStyles.sourceRow}
            >
              <GroupedRowIcon symbolName="rectangle.stack" dark={dark} />
              <View style={homeStyles.sourceCopy}>
                <Text numberOfLines={1} style={[homeStyles.sourceTitle, {color: foreground}]}>
                  远程媒体与网盘
                </Text>
                <Text numberOfLines={1} style={[homeStyles.sourceSubtitle, {color: secondary}]}>
                  {mediaServerCount > 0 ? `已接入 ${mediaServerCount} 个远端来源` : '接入 Emby / Jellyfin / OpenList / WebDAV'}
                </Text>
              </View>
              <View style={homeStyles.sourceRight}>
                <Text style={[homeStyles.sourceCount, {color: secondary}]}>
                  {mediaServerCount > 0 ? `${mediaServerCount} 台` : '未连接'}
                </Text>
                <OrvexSymbol
                  accessibilityElementsHidden
                  importantForAccessibility="no"
                  symbolName="chevron.right"
                  pointSize={13}
                  weight={2}
                  tintHex={theme.labelTertiary}
                  style={homeStyles.sourceChevron}
                />
              </View>
            </Pressable>
          </>
        ) : null}
      </GroupedListV2>
      {model.fileCount > 0 ? null : (
        <View style={homeStyles.collapsedSections}>
          {sections.filter(section => section.module.visible).map(({module}) => (
            <View key={module.id} testID={`home-section-${module.id}`} />
          ))}
        </View>
      )}
      <HomeCustomizationSheet visible={customizeVisible} onClose={onCloseCustomize} modules={preferences.modules} loaded={preferences.loaded} error={preferences.error}
        onSave={preferences.update} onRetry={preferences.retry} media={media} history={history} metadataRecords={metadataRecords}
        dark={dark} foreground={foreground} secondary={secondary} accent={accent} />
    </View>
  );
}
