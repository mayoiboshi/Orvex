import React from 'react';
import {Pressable, StyleSheet, Text, useWindowDimensions, View} from 'react-native';

import {animeDisplayTitle, parseAnimeFilename} from '../media/animeFilename';
import {formatTime} from '../media/displayFormat';
import type {FolderRootV1} from '../media/folderLibrary';
import {
  isContinuingPlayback,
  type ImportedMedia,
  type LibraryStateV1,
} from '../media/libraryState';
import type {AnimeMetadataRecord} from '../metadata/animeModels';
import {
  allowedBangumiPosterUrl,
  getConfirmedAnimeSubject,
  type AnimeLibraryWork,
} from '../metadata/metadataLibrary';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {ThumbnailVisibilityItem} from '../native/thumbnailVisibility';
import {getOrvexTheme, orvexRadius, orvexType} from '../ui/designTokens';
import {MediaCover, PrimaryButton, SectionHeading} from '../ui/mediaComponents';
import {GroupedListV2, GroupedRowDivider, GroupedRowIcon} from '../ui/V2Chrome';

export function WorkDetailPage({
  work,
  metadataRecords,
  dark,
  foreground,
  secondary,
  accent,
  wide = false,
  pageInset = 20,
  history = [],
  folderRoots = [],
  onPlayMedia,
  onOpenMetadata,
}: {
  work: AnimeLibraryWork;
  metadataRecords: Record<string, AnimeMetadataRecord>;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  wide?: boolean;
  pageInset?: number;
  history?: LibraryStateV1['history'];
  folderRoots?: FolderRootV1[];
  onPlayMedia: (media: ImportedMedia, queue?: ImportedMedia[]) => void;
  onOpenMetadata: (media: ImportedMedia[]) => void;
}) {
  const {width} = useWindowDimensions();
  const theme = getOrvexTheme(dark);
  const historyById = new Map(history.map(item => [item.mediaId, item]));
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
  const posterUri = allowedBangumiPosterUrl(work.subject?.posterUrl ?? null) ?? undefined;
  const displayTitle = work.subject ? (work.subject.nameCn || work.subject.name) : work.title;
  const originalTitle = work.subject?.name && work.subject.name !== displayTitle ? work.subject.name : '';
  const metaParts = [
    work.subject?.date?.slice(0, 4),
    `${work.files.length} 集`,
    work.subject?.platform,
    work.subject?.score && work.subject.score > 0 ? `★ ${work.subject.score.toFixed(1)}` : null,
  ].filter(Boolean);

  const fileIds = new Set(work.files.map(item => item.id));
  const latestContinueRecord = history.find(record => fileIds.has(record.mediaId) && isContinuingPlayback(record));
  const continueTarget = latestContinueRecord
    ? work.files.find(item => item.id === latestContinueRecord.mediaId) ?? work.files[0]
    : work.files[0];
  const continueEpisode = continueTarget ? parseAnimeFilename(continueTarget.name).episode : undefined;
  const primaryLabel = latestContinueRecord
    ? (continueEpisode !== undefined ? `继续第 ${continueEpisode} 集` : '继续播放')
    : '播放第一集';

  const watchedCount = work.files.filter(item => {
    const rec = historyById.get(item.id);
    return Boolean(rec && rec.durationMs > 0 && rec.positionMs > 0);
  }).length;

  const cols = wide ? 4 : 2;
  const availWidth = Math.max(0, width - pageInset * 2);
  const episodeCardWidth = (availWidth - 12 * (cols - 1)) / cols;
  const matchedRoot = work.representative.folderGrant
    ? folderRoots.find(root => root.grant === work.representative.folderGrant)
    : undefined;
  const sourceLabel = matchedRoot?.name ?? '本地导入';
  const matchStatus = work.subject
    ? (work.origin === 'bangumi' ? '已确认' : '已匹配')
    : '未匹配';

  return (
    <View testID="work-episode-detail" style={detailStyles.root}>
      <View style={[detailStyles.hero, wide && detailStyles.heroWide, {backgroundColor: theme.heroFallback}]}>
        <ThumbnailVisibilityItem itemKey={`work-hero-${work.key}`} style={StyleSheet.absoluteFill}>
          {thumbnailVisible => (
            <MediaCover
              media={work.representative}
              dark={dark}
              compact={false}
              backdrop
              posterUri={posterUri}
              showFilename={false}
              thumbnailVisible={thumbnailVisible}
            />
          )}
        </ThumbnailVisibilityItem>
        <View
          pointerEvents="none"
          style={[
            StyleSheet.absoluteFill,
            {backgroundImage: `linear-gradient(180deg, rgba(0,0,0,0.08) 18%, ${theme.canvas} 100%)`},
          ]}
        />
        <View style={[detailStyles.heroCopyRow, {paddingHorizontal: pageInset}]}>
          {wide ? (
            <View style={detailStyles.heroPosterShadow}>
              <MediaCover
                media={work.representative}
                dark={dark}
                compact={false}
                poster
                posterWidth={150}
                posterUri={posterUri}
                showFilename={false}
                thumbnailVisible
              />
            </View>
          ) : null}
          <View style={detailStyles.heroMetaColumn}>
            {originalTitle ? (
              <Text numberOfLines={1} style={[detailStyles.originalTitle, {color: secondary}]}>
                {originalTitle}
              </Text>
            ) : null}
            <Text accessibilityRole="header" numberOfLines={2} style={[detailStyles.heroTitle, {color: foreground}]}>
              {displayTitle}
            </Text>
            <Text numberOfLines={1} style={[detailStyles.heroMeta, {color: secondary}]}>
              {metaParts.join(' · ')}
            </Text>
          </View>
        </View>
      </View>

      <View style={[detailStyles.body, {paddingHorizontal: pageInset}]}>
        {work.files.length > 0 ? (
          <View style={detailStyles.actionRow}>
            <PrimaryButton
              label={primaryLabel}
              symbolName="play.fill"
              accent={accent}
              labelColor={theme.onAccent}
              style={detailStyles.primaryCta}
              onPress={() => onPlayMedia(continueTarget, confirmedQueue)}
            />
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="匹配或更正番剧资料"
              onPress={() => onOpenMetadata(work.files)}
              style={[detailStyles.actionCircle, !dark && detailStyles.actionCircleLight]}
            >
              <OrvexGlassSurface style={StyleSheet.absoluteFill} />
              <OrvexSymbol
                accessibilityElementsHidden
                importantForAccessibility="no"
                symbolName="sparkles"
                pointSize={18}
                weight={2}
                tintHex={foreground}
                style={detailStyles.actionCircleGlyph}
              />
            </Pressable>
          </View>
        ) : null}

        {work.subject?.summary?.trim() ? (
          <Text numberOfLines={4} style={[detailStyles.summary, {color: secondary}]}>
            {work.subject.summary.trim()}
          </Text>
        ) : null}

        <SectionHeading
          title={work.episodeBased ? '剧集' : '文件'}
          action={`已看 ${watchedCount}/${work.files.length}`}
          foreground={foreground}
          secondary={secondary}
        />

        {sections.map(([season, items]) => (
          <View key={season} style={detailStyles.seasonSection}>
            {work.episodeBased && work.seasons.length > 1 ? (
              <SectionHeading
                title={`第 ${season} 季`}
                action={`${items.length} 集`}
                foreground={foreground}
                secondary={secondary}
              />
            ) : null}
            <View testID="work-episode-list" style={detailStyles.episodeGrid}>
              {items.map(item => {
                const parsed = parseAnimeFilename(item.name);
                const episode = parsed.episode === undefined ? '' : `第 ${parsed.episode} 集`;
                const linkedSubject = getConfirmedAnimeSubject(item, metadataRecords);
                const rec = historyById.get(item.id);
                const progressRatio = rec && rec.durationMs > 0 && Number.isFinite(rec.positionMs)
                  ? Math.max(0, Math.min(1, rec.positionMs / rec.durationMs))
                  : 0;
                const watchedDone = progressRatio >= 0.9;
                const remainingMs = rec && rec.durationMs > 0 ? Math.max(0, rec.durationMs - rec.positionMs) : 0;
                const titleText = episode || (linkedSubject ? `${linkedSubject.nameCn || linkedSubject.name}` : animeDisplayTitle(item.name));
                const subText = watchedDone
                  ? '已看完'
                  : remainingMs > 0
                    ? `剩余 ${formatTime(remainingMs)}`
                    : rec && rec.durationMs > 0
                      ? formatTime(rec.durationMs)
                      : `导入于 ${new Date(item.importedAtMs).toLocaleDateString()}`;
                const isCurrentTarget = latestContinueRecord?.mediaId === item.id;
                return (
                  <ThumbnailVisibilityItem
                    key={item.id}
                    itemKey={item.id}
                    style={{width: episodeCardWidth}}
                  >
                    {thumbnailVisible => (
                      <Pressable
                        accessibilityRole="button"
                        accessibilityLabel={`播放 ${item.name}`}
                        onPress={() => onPlayMedia(item, confirmedQueue)}
                        style={detailStyles.episodeCard}
                      >
                        <View
                          style={[
                            detailStyles.episodeArtwork,
                            isCurrentTarget && [detailStyles.episodeArtworkCurrent, {borderColor: accent}],
                          ]}
                        >
                          <MediaCover
                            media={item}
                            dark={dark}
                            compact={false}
                            backdrop
                            showFilename={false}
                            thumbnailVisible={thumbnailVisible}
                          />
                          {watchedDone ? (
                            <View style={detailStyles.watchedBadge}>
                              <Text style={detailStyles.watchedBadgeText}>已看</Text>
                            </View>
                          ) : null}
                          {!watchedDone && progressRatio > 0.01 ? (
                            <View style={detailStyles.episodeProgressTrack}>
                              <View style={[detailStyles.episodeProgressFill, {width: `${Math.round(progressRatio * 100)}%`}]} />
                            </View>
                          ) : null}
                        </View>
                        <Text numberOfLines={1} style={[detailStyles.episodeTitle, {color: foreground}]}>
                          {titleText}
                        </Text>
                        <Text numberOfLines={1} style={[detailStyles.episodeCaption, {color: secondary}]}>
                          {subText}
                        </Text>
                      </Pressable>
                    )}
                  </ThumbnailVisibilityItem>
                );
              })}
            </View>
          </View>
        ))}

        <GroupedListV2 dark={dark}>
          <View style={detailStyles.infoRow}>
            <GroupedRowIcon symbolName="folder" dark={dark} />
            <View style={detailStyles.infoLabelWrap}>
              <Text style={[detailStyles.infoLabel, {color: foreground}]}>来源</Text>
            </View>
            <Text numberOfLines={1} style={[detailStyles.infoValue, {color: secondary}]}>
              {sourceLabel}
            </Text>
          </View>
          <GroupedRowDivider dark={dark} hasIcon />
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="编辑 Bangumi 资料"
            onPress={() => onOpenMetadata(work.files)}
            style={detailStyles.infoRow}
          >
            <GroupedRowIcon symbolName="sparkles" dark={dark} />
            <View style={detailStyles.infoLabelWrap}>
              <Text style={[detailStyles.infoLabel, {color: foreground}]}>Bangumi 资料</Text>
            </View>
            <View style={detailStyles.infoRight}>
              <Text style={[detailStyles.infoValue, {color: secondary}]}>{matchStatus}</Text>
              <OrvexSymbol
                accessibilityElementsHidden
                importantForAccessibility="no"
                symbolName="chevron.right"
                pointSize={13}
                weight={2}
                tintHex={theme.labelTertiary}
                style={detailStyles.infoChevron}
              />
            </View>
          </Pressable>
        </GroupedListV2>
      </View>
    </View>
  );
}

const detailStyles = StyleSheet.create({
  root: {gap: 18},
  hero: {minHeight: 420, width: '100%', justifyContent: 'flex-end', overflow: 'hidden'},
  heroWide: {minHeight: 380},
  heroCopyRow: {flexDirection: 'row', alignItems: 'flex-end', gap: 16, paddingBottom: 16},
  heroPosterShadow: {
    borderRadius: orvexRadius.m,
    overflow: 'hidden',
    shadowColor: '#000000',
    shadowOpacity: 0.3,
    shadowRadius: 16,
    shadowOffset: {width: 0, height: 8},
  },
  heroMetaColumn: {flex: 1, minWidth: 0, gap: 4},
  originalTitle: {...orvexType.caption, fontWeight: '600', letterSpacing: 1.2},
  heroTitle: {...orvexType.title1},
  heroMeta: {...orvexType.footnote},
  body: {gap: 18},
  actionRow: {flexDirection: 'row', alignItems: 'center', gap: 10},
  primaryCta: {flex: 1, justifyContent: 'center'},
  actionCircle: {width: 44, height: 44, borderRadius: orvexRadius.capsule, overflow: 'hidden', alignItems: 'center', justifyContent: 'center'},
  actionCircleLight: {
    backgroundColor: 'rgba(255, 255, 255, 0.72)',
    borderWidth: StyleSheet.hairlineWidth,
    borderColor: 'rgba(20, 30, 60, 0.08)',
  },
  actionCircleGlyph: {width: 19, height: 19},
  summary: {...orvexType.subhead, lineHeight: 22},
  seasonSection: {gap: 12},
  episodeGrid: {flexDirection: 'row', flexWrap: 'wrap', gap: 12, rowGap: 14},
  episodeCard: {gap: 5},
  episodeArtwork: {width: '100%', aspectRatio: 16 / 9, borderRadius: orvexRadius.m, overflow: 'hidden', position: 'relative'},
  episodeArtworkCurrent: {borderWidth: 2},
  watchedBadge: {
    position: 'absolute',
    top: 8,
    left: 8,
    height: 22,
    paddingHorizontal: 8,
    borderRadius: orvexRadius.capsule,
    backgroundColor: 'rgba(0,0,0,0.48)',
    justifyContent: 'center',
  },
  watchedBadgeText: {fontSize: 11, fontWeight: '700', color: '#FFFFFF'},
  episodeProgressTrack: {
    position: 'absolute',
    left: 8,
    right: 8,
    bottom: 8,
    height: 4,
    borderRadius: 2,
    backgroundColor: 'rgba(255,255,255,0.28)',
    overflow: 'hidden',
  },
  episodeProgressFill: {height: '100%', backgroundColor: '#FFFFFF', borderRadius: 2},
  episodeTitle: {...orvexType.footnote, fontWeight: '600'},
  episodeCaption: {...orvexType.caption},
  infoRow: {minHeight: 52, paddingHorizontal: 16, paddingVertical: 10, flexDirection: 'row', alignItems: 'center', gap: 12},
  infoLabelWrap: {flex: 1, minWidth: 0},
  infoLabel: {...orvexType.callout},
  infoRight: {flexDirection: 'row', alignItems: 'center', gap: 6, flexShrink: 0},
  infoValue: {...orvexType.subhead, maxWidth: 160},
  infoChevron: {width: 14, height: 14},
});
