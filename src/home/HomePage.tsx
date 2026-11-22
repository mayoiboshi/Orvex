import React, {useEffect, useMemo, useState} from 'react';
import {Pressable, StyleSheet, Text, View} from 'react-native';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {getOrvexTheme} from '../ui/designTokens';
import {OrvexThumbnail} from '../native/OrvexThumbnail';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {ThumbnailVisibilityItem, ThumbnailVisibilityViewport} from '../native/thumbnailVisibility';
import {animeDisplayTitle, parseAnimeFilename} from '../media/animeFilename';
import {type ImportedMedia, type LibraryStateV1} from '../media/libraryState';
import {buildHomeViewModel, type HomeViewModel} from './homeViewModel';
import type {AnimeMetadataRecord} from '../metadata/animeModels';
import {getConfirmedAnimeSubject} from '../metadata/metadataLibrary';
import {formatTime, localMediaCaption} from '../media/displayFormat';
import {MediaCover, PrimaryButton, SectionHeading} from '../ui/mediaComponents';
import {styles} from '../ui/styles';
import {homeStyles} from './homeStyles';
import {HomeCustomizationSheet} from './HomeCustomizationSheet';
import {projectHomeModules} from '../homepage/homeModules';
import {useHomeModulePreferences} from '../homepage/homeModulePreferences';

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

export function HomePage({
  dark,
  foreground,
  secondary,
  accent,
  wide,
  recentCardWidth,
  recentGridGap,
  onOpenPlayer,
  onOpenLibrary,
  onOpenHistory,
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
  customizeVisible = false,
  onCloseCustomize = () => {},
}: {
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  wide: boolean;
  recentCardWidth: number;
  recentGridGap: number;
  onOpenPlayer: () => void;
  onOpenLibrary: () => void;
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
  customizeVisible?: boolean;
  onCloseCustomize?: () => void;
}) {
  const theme = getOrvexTheme(dark);
  const surfaceColor = theme.surface;
  const heroColor = theme.heroFallback;
  const recentGridItemWidthStyle = {width: recentCardWidth};
  const model = useMemo(() => viewModel ?? buildHomeViewModel(media, history, metadataRecords, showContinue), [viewModel, media, history, metadataRecords, showContinue]);
  const resumeRecord = model.featured?.record;
  const resumeMedia = model.featured?.media;
  const resumeEpisode = resumeMedia ? parseAnimeFilename(resumeMedia.name).episode : undefined;
  const recentHistory = model.compactContinues;
  const preferences = useHomeModulePreferences();
  const sections = useMemo(() => projectHomeModules(media, history, metadataRecords, preferences.modules), [media, history, metadataRecords, preferences.modules]);
  const status = !libraryReady ? 'loading' : storageIssue ? 'error' : model.fileCount === 0 ? 'empty' : 'ready';
  const heroTitle = status === 'loading' ? '正在读取媒体库…' : status === 'error' ? '媒体库需要注意' : status === 'empty' ? '从这里开始观看' : '选择一部开始观看';

  return (
    <View style={[styles.pageBody, wide && styles.pageBodyHomeWide]}>
      {storageIssue ? <View accessibilityRole="alert" testID="home-storage-issue" style={[homeStyles.libraryCard, {backgroundColor: surfaceColor}]}>
        <Text style={[styles.cardTitleSmall, {color: foreground}]}>媒体库提示</Text>
        <Text style={[styles.bodyText, {color: secondary}]}>{storageIssue}</Text>
      </View> : null}
      {showContinue ? (
        <SectionHeading
          title="继续观看"
          action="播放记录  ›"
          compactHome
          foreground={foreground}
          secondary={secondary}
          onAction={onOpenHistory}
        />
      ) : null}
      <ThumbnailVisibilityViewport style={homeStyles.resumeSection}>
        <View testID="home-hero" style={[homeStyles.hero, wide && homeStyles.heroWide, {backgroundColor: heroColor}]}>
          {resumeMedia ? (
            <ThumbnailVisibilityItem itemKey={resumeMedia.id} style={StyleSheet.absoluteFill}>
              {thumbnailVisible => <MediaCover media={resumeMedia} dark={dark} compact={false} backdrop showFilename={false} thumbnailVisible={thumbnailVisible} />}
            </ThumbnailVisibilityItem>
          ) : null}
          {resumeMedia ? <View testID="home-hero-gradient" pointerEvents="none" accessible={false} accessibilityElementsHidden style={[StyleSheet.absoluteFill, homeStyles.heroGradient]} /> : null}
          <View style={[homeStyles.heroContent, !resumeMedia && homeStyles.emptyContent]}>
            <Text accessibilityLabel={resumeMedia?.name} testID="home-hero-title" numberOfLines={3} style={[homeStyles.heroTitle, resumeMedia ? homeStyles.heroForeground : {color: foreground}]}>
              {resumeMedia ? homeContinueTitle(resumeMedia, metadataRecords) : heroTitle}
            </Text>
            {resumeMedia && resumeEpisode !== undefined ? <Text testID="home-hero-episode" style={[styles.bodyText, homeStyles.heroSecondary]}>第 {resumeEpisode} 集</Text> : null}
            <Text testID="home-hero-timing" style={[styles.bodyText, resumeMedia ? homeStyles.heroSecondary : {color: secondary}]}>
              {resumeRecord && resumeMedia ? homeWatchedCaption(resumeRecord.positionMs, resumeRecord.durationMs) : status === 'loading' ? '请稍候，正在读取本机记录。' : status === 'error' ? '请查看上方提示；已有记录不会因此被清除。' : model.fileCount > 0 ? '在媒体库选择视频，或继续添加新内容。' : '添加本地视频，字幕与观看进度会留在这里。'}
            </Text>
            <View testID="home-hero-cta" style={homeStyles.heroPlayRow}>
            {libraryReady ? <PrimaryButton label={resumeMedia ? '继续播放' : status === 'empty' ? '导入视频' : '查看媒体库'} symbolName={resumeMedia ? 'play.fill' : status === 'empty' ? 'plus' : 'rectangle.stack'} accent={resumeMedia ? '#EDF5FF' : accent} onPress={() => resumeMedia ? onResume(resumeMedia) : status === 'empty' ? onOpenPlayer() : onOpenLibrary()} /> : null}
            </View>
            {resumeRecord && resumeMedia ? <View testID="home-hero-progress" style={[styles.progressTrack, homeStyles.heroProgress]}><View style={[styles.progressFill, {width: `${Math.max(0, Math.min(100, Math.round(resumeRecord.positionMs / Math.max(1, resumeRecord.durationMs) * 100)))}%`, backgroundColor: accent}]} /></View> : null}
          </View>
        </View>
        {recentHistory.length > 0 ? (
          <View testID="home-continue-cards" style={homeStyles.resumeCards}>
            {recentHistory.map(({media: item, record}) => (
              <ThumbnailVisibilityItem key={item.id} itemKey={item.id} style={homeStyles.resumeCardSlot}>
                {thumbnailVisible => <Pressable accessibilityRole="button" accessibilityLabel={`继续播放 ${item.name}`} onPress={() => onResume(item)} style={homeStyles.resumeCard}>
                  <View style={homeStyles.resumeArtwork}>
                    <MediaCover media={item} dark={dark} compact={false} backdrop showFilename={false} thumbnailVisible={thumbnailVisible} />
                  </View>
                  <View style={homeStyles.resumeCopy}>
                    <Text numberOfLines={2} style={[homeStyles.resumeTitle, {color: foreground}]}>{homeContinueTitle(item, metadataRecords)}</Text>
                    <Text style={[styles.bodyText, {color: secondary}]}>{homePlaybackCaption(item.name, record.positionMs, record.durationMs)}</Text>
                  </View>
                </Pressable>}
              </ThumbnailVisibilityItem>
            ))}
          </View>
        ) : null}
      </ThumbnailVisibilityViewport>

      {preferences.error ? <View accessibilityRole="alert"><Text style={[styles.bodyText, {color: secondary}]}>{preferences.error}</Text></View> : null}
      {sections.filter(section => section.module.visible).map(({module, items: recentWorks, total}) => (
        <View key={module.id} testID={`home-section-${module.id}`}>
          <SectionHeading
            title={module.name}
            action={`${total} 部 · 媒体库  ›`}
            compactHome
            foreground={foreground}
            secondary={secondary}
            onAction={onOpenLibrary}
          />
          {module.kind === 'unwatched' ? <Text style={[styles.bodyText, {color: secondary}]}>已添加但未开始</Text> : null}
          {module.kind === 'smart' ? <Text style={[styles.bodyText, {color: secondary}]}>包含符合条件的视频</Text> : null}
          {recentWorks.length === 0 ? <Text testID={`home-section-empty-${module.id}`} style={[styles.bodyText, {color: secondary}]}>{!libraryReady ? '正在读取媒体…' : module.kind === 'rated' ? '暂无有评分的作品' : '暂无符合条件的内容'}</Text> : null}
          <ThumbnailVisibilityViewport testID={module.kind === 'added' ? 'home-recent-grid' : `home-grid-${module.id}`} style={[styles.recentGrid, {gap: recentGridGap}]}>
            {recentWorks.map(work => (
              <ThumbnailVisibilityItem
                key={work.key}
                itemKey={work.representative.id}
                style={[styles.recentGridItem, recentGridItemWidthStyle]}
              >
                {thumbnailVisible => (
                  <View style={styles.homeRecentItem}>
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel={work.kind === 'bangumi' ? `打开作品 ${work.title}` : `播放 ${work.representative.name}`}
                      onPress={() => work.kind === 'bangumi' ? onOpenAnimeWork(work.key) : onPlayMedia(work.representative)}
                      style={styles.thumbnailItemPressable}
                    >
                      {work.subject ? (
                        <MediaCover media={work.representative} dark={dark} compact={false} poster posterWidth={recentCardWidth} thumbnailVisible={thumbnailVisible} posterUri={work.posterUrl ?? undefined} showFilename={false} />
                      ) : (
                        <MediaCover media={work.representative} dark={dark} compact={false} poster posterWidth={recentCardWidth} thumbnailVisible={thumbnailVisible} showFilename />
                      )}
                      <Text numberOfLines={2} style={[styles.recentGridName, {color: foreground}]}>{work.title}</Text>
                      <Text style={[styles.recentGridDate, {color: secondary}]}>{work.subject ? `${work.subject.date?.slice(0, 4) || '年份未知'} · ${Number.isFinite(work.subject.score) && (work.subject.score ?? 0) > 0 && (work.subject.score ?? 0) <= 10 ? work.subject.score!.toFixed(1) : '评分未知'} · ${work.subject.totalEpisodes ? `${work.subject.totalEpisodes} 集 · ` : ''}Bangumi` : localMediaCaption(work.representative.name)}</Text>
                    </Pressable>
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel={`查看或更正 ${work.title} 番剧资料`}
                      accessibilityHint={work.kind === 'bangumi' ? `作用于同组 ${work.files.length} 个视频` : '作用于此视频'}
                      onPress={() => onOpenMetadata(work.kind === 'bangumi' ? work.files : [work.representative])}
                      style={styles.homeRecentInfoAction}
                    >
                      <OrvexGlassSurface style={StyleSheet.absoluteFill} />
                      <OrvexSymbol
                        accessibilityElementsHidden
                        importantForAccessibility="no"
                        symbolName="info.circle"
                        pointSize={17}
                        weight={1}
                        tintHex={accent}
                        style={styles.homeRecentInfoGlyph}
                      />
                    </Pressable>
                  </View>
                )}
              </ThumbnailVisibilityItem>
            ))}
          </ThumbnailVisibilityViewport>
        </View>
      ))}

      <SectionHeading
        title="我的媒体库"
        action="查看全部  ›"
        compactHome
        foreground={foreground}
        secondary={secondary}
        onAction={onOpenLibrary}
      />
      <Pressable accessibilityRole="button" accessibilityLabel="打开本地媒体库" onPress={onOpenLibrary}>
        <View style={[styles.collectionCard, homeStyles.libraryCard, {backgroundColor: surfaceColor}]}>
          {model.fileCount > 0 ? (
            <HomeLibraryPreview media={model.media} dark={dark} accent={accent} />
          ) : (
            <View style={[styles.collectionIcon, {backgroundColor: theme.accentSoft}]}>
              <OrvexSymbol
                accessibilityElementsHidden
                importantForAccessibility="no"
                symbolName="play.rectangle.on.rectangle"
                pointSize={24}
                weight={1}
                tintHex={accent}
                style={styles.collectionGlyph}
              />
            </View>
          )}
          <View style={styles.recentText}>
            <Text style={[styles.cardTitleSmall, { color: foreground }]}>本地视频</Text>
            <Text style={[styles.bodyText, { color: secondary }]}>
              {libraryReady ? `${model.workCount} 部作品 · ${model.fileCount} 个文件` : '正在读取媒体库…'}
            </Text>
          </View>
          <Text style={[styles.mediaRowAction, {color: accent}]}>›</Text>
        </View>
      </Pressable>
      <HomeCustomizationSheet visible={customizeVisible} onClose={onCloseCustomize} modules={preferences.modules} loaded={preferences.loaded} error={preferences.error}
        onSave={preferences.update} onRetry={preferences.retry} media={media} history={history} metadataRecords={metadataRecords}
        dark={dark} foreground={foreground} secondary={secondary} accent={accent} />
    </View>
  );
}

function HomeLibraryPreview({media, dark, accent}: {media: ImportedMedia[]; dark: boolean; accent: string}) {
  const previews = media.slice(0, 3).reverse();
  const coverColors = dark
    ? ['#23364D', '#34334F', '#27443F', '#45364B']
    : ['#E1EAF3', '#E8E4F2', '#DDEBE6', '#ECE1E2'];

  return (
    <ThumbnailVisibilityViewport
      accessibilityElementsHidden
      importantForAccessibility="no-hide-descendants"
      style={[styles.collectionPreview, {width: 42 + (previews.length - 1) * 16}]}
    >
      {previews.map((item, index) => {
        const stackIndex = previews.length - index - 1;
        const hash = [...item.id].reduce((value, character) => value + character.charCodeAt(0), 0);
        return (
          <ThumbnailVisibilityItem
            key={item.id}
            itemKey={item.id}
            style={[styles.collectionPreviewTile, {
              left: stackIndex * 16,
              top: stackIndex * 4,
              bottom: stackIndex * 4,
            }]}
          >
            {thumbnailVisible => (
              <HomeLibraryPreviewTile
                media={item}
                backgroundColor={coverColors[hash % coverColors.length]}
                accent={accent}
                thumbnailVisible={thumbnailVisible}
              />
            )}
          </ThumbnailVisibilityItem>
        );
      })}
    </ThumbnailVisibilityViewport>
  );
}

function HomeLibraryPreviewTile({
  media,
  backgroundColor,
  accent,
  thumbnailVisible,
}: {
  media: ImportedMedia;
  backgroundColor: string;
  accent: string;
  thumbnailVisible: boolean;
}) {
  const [thumbnailReady, setThumbnailReady] = useState(false);
  useEffect(() => setThumbnailReady(false), [media.id, media.relativePath, media.fileGrant, media.fileIdentity, media.folderGrant, media.folderPath, thumbnailVisible]);
  const showThumbnail = thumbnailVisible && thumbnailReady;
  return (
    <View style={[styles.collectionPreviewTileContent, StyleSheet.absoluteFill, {backgroundColor}]}>
      <OrvexThumbnail
        pointerEvents="none"
        mediaId={media.id}
        relativePath={media.relativePath}
        folderGrant={media.folderGrant}
        folderPath={media.folderPath}
        fileGrant={media.fileGrant}
        fileIdentity={media.fileIdentity}
        visible={thumbnailVisible}
        style={StyleSheet.absoluteFill}
        onThumbnailReady={() => setThumbnailReady(true)}
      />
      {!showThumbnail ? (
        <OrvexSymbol
          accessibilityElementsHidden
          importantForAccessibility="no"
          symbolName={media.name.toLocaleUpperCase().endsWith('.MP3') ? 'music.note' : 'play.fill'}
          pointSize={14}
          weight={2}
          tintHex={accent}
          style={styles.collectionPreviewGlyph}
        />
      ) : null}
    </View>
  );
}
