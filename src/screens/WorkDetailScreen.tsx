import React, {useEffect, useMemo, useState} from 'react';
import {
  ActivityIndicator,
  Image,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  useWindowDimensions,
  View,
} from 'react-native';

import {animeDisplayTitle, parseAnimeFilename} from '../media/animeFilename';
import {formatTime} from '../media/displayFormat';
import type {FolderRootV1} from '../media/folderLibrary';
import {
  hasStartedPlayback,
  isCompletedPlayback,
  isContinuingPlayback,
  playbackProgressRatio,
  type ImportedMedia,
  type LibraryStateV1,
} from '../media/libraryState';
import type {AnimeEpisode, AnimeMetadataRecord} from '../metadata/animeModels';
import {
  allowedBangumiPosterUrl,
  getConfirmedAnimeSubject,
  type AnimeLibraryWork,
} from '../metadata/metadataLibrary';
import {hasTmdbCredentials, summarizeMetadataProviderSettings} from '../metadata/metadataProviderStore';
import {
  formatOriginCountry,
  type ExternalRatings,
  type TmdbEpisodeDetail,
} from '../metadata/tmdbModels';
import {useWorkEnrichment} from '../metadata/useWorkEnrichment';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {ThumbnailVisibilityItem} from '../native/thumbnailVisibility';
import {getOrvexTheme, orvexDarkPalette, orvexLightPalette, orvexRadius, orvexType} from '../ui/designTokens';
import {MediaCover, PrimaryButton, SectionHeading} from '../ui/mediaComponents';
import {GroupedListV2, GroupedRowDivider, GroupedRowIcon} from '../ui/V2Chrome';

function formatSlashDate(value: string | undefined): string {
  if (!value) return '';
  const match = /^(\d{4})-(\d{2})-(\d{2})/.exec(value.trim());
  if (!match) return value.trim();
  return `${match[1]}/${Number(match[2])}/${Number(match[3])}`;
}

function findBangumiEpisode(
  episodes: AnimeEpisode[],
  episodeNumber: number | undefined,
): AnimeEpisode | undefined {
  if (episodeNumber === undefined) return undefined;
  return episodes.find(ep => ep.ep === episodeNumber || ep.sort === episodeNumber);
}

function findTmdbEpisode(
  episodes: TmdbEpisodeDetail[] | undefined,
  episodeNumber: number | undefined,
): TmdbEpisodeDetail | undefined {
  if (!episodes || episodeNumber === undefined) return undefined;
  return episodes.find(ep => ep.episodeNumber === episodeNumber);
}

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
  onOpenProviderSettings,
  onSearchResources,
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
  onPlayMedia: (media: ImportedMedia, queue?: ImportedMedia[], explicitPositionMs?: number) => void;
  onOpenMetadata: (media: ImportedMedia[]) => void;
  onOpenProviderSettings?: () => void;
  onSearchResources?: (title: string) => void;
}) {
  const {width} = useWindowDimensions();
  const theme = getOrvexTheme(dark);
  const historyById = useMemo(
    () => new Map(history.map(item => [item.mediaId, item])),
    [history],
  );

  const seasonFiles = useMemo(() => {
    const map = new Map<number, ImportedMedia[]>();
    for (const item of work.files) {
      const season = parseAnimeFilename(item.name).season ?? 1;
      const items = map.get(season) ?? [];
      items.push(item);
      map.set(season, items);
    }
    return map;
  }, [work.files]);

  const fileIds = useMemo(() => new Set(work.files.map(item => item.id)), [work.files]);
  const latestContinueRecord = history.find(record => fileIds.has(record.mediaId) && isContinuingPlayback(record));
  const continueTarget = latestContinueRecord
    ? work.files.find(item => item.id === latestContinueRecord.mediaId) ?? work.files[0]
    : work.files[0];

  const defaultSeason = useMemo(() => {
    if (continueTarget) {
      const parsedSeason = parseAnimeFilename(continueTarget.name).season;
      if (parsedSeason !== undefined) return parsedSeason;
    }
    const localSeasons = [...seasonFiles.keys()].sort((left, right) => left - right);
    return localSeasons[0] ?? 1;
  }, [continueTarget, seasonFiles]);

  const [selectedSeason, setSelectedSeason] = useState<number>(defaultSeason);
  const [clearlogoFailedUrl, setClearlogoFailedUrl] = useState<string | null>(null);
  const [summaryExpanded, setSummaryExpanded] = useState(false);

  useEffect(() => {
    setSelectedSeason(defaultSeason);
    setClearlogoFailedUrl(null);
    setSummaryExpanded(false);
  }, [defaultSeason, work.key]);

  const {
    enrichment,
    bangumiEpisodes,
    ratings,
    providerSettings,
    loading: enrichmentLoading,
    error: enrichmentError,
    refresh: refreshEnrichment,
  } = useWorkEnrichment(work, selectedSeason);

  const confirmedQueue = work.origin === 'bangumi' && work.episodeBased && work.files.length > 1 ? work.files : undefined;
  const bangumiPosterUri = allowedBangumiPosterUrl(work.subject?.posterUrl ?? null) ?? undefined;
  const heroBackdropUri = enrichment?.backdropUrl ?? bangumiPosterUri;
  const heroPosterUri = enrichment?.posterUrl ?? bangumiPosterUri;
  const clearlogoUri =
    enrichment?.clearlogoUrl && clearlogoFailedUrl !== enrichment.clearlogoUrl
      ? enrichment.clearlogoUrl
      : undefined;

  const displayTitle = enrichment?.title || (work.subject ? (work.subject.nameCn || work.subject.name) : work.title);
  const originalTitle =
    (enrichment?.originalTitle && enrichment.originalTitle !== displayTitle ? enrichment.originalTitle : '') ||
    (work.subject?.name && work.subject.name !== displayTitle ? work.subject.name : '');

  const primaryScore = ratings?.tmdb?.score ?? ratings?.bangumi?.score ?? work.subject?.score ?? null;
  const premiereText = formatSlashDate(enrichment?.firstAirDate || work.subject?.date);
  const originText =
    enrichment && enrichment.originCountries.length > 0
      ? enrichment.originCountries.map(formatOriginCountry).filter(Boolean).join('/')
      : work.subject?.platform ?? '';
  const genreText = enrichment && enrichment.genres.length > 0 ? enrichment.genres.slice(0, 3).join(', ') : '';
  const contentRating = enrichment?.contentRating ?? '';

  const isMovie =
    !work.episodeBased ||
    enrichment?.mediaType === 'movie' ||
    /剧场版|电影|movie/i.test(work.subject?.platform ?? '');
  const totalEpisodesCount = enrichment?.totalEpisodes ?? work.subject?.totalEpisodes ?? null;
  const runtimeMinutes = enrichment?.episodeRuntimeMinutes ?? null;
  const specParts = isMovie
    ? [
        work.subject?.platform || '剧场版',
        runtimeMinutes ? `${runtimeMinutes} 分钟` : null,
        work.files.length > 1 ? `${work.files.length} 个文件` : null,
      ].filter(Boolean)
    : [
        totalEpisodesCount !== null
          ? `共 ${totalEpisodesCount} 集（找到 ${work.files.length} 集）`
          : `找到 ${work.files.length} 集`,
        runtimeMinutes ? `${runtimeMinutes} 分钟` : null,
      ].filter(Boolean);

  const continueEpisode = continueTarget ? parseAnimeFilename(continueTarget.name).episode : undefined;
  const primaryLabel = isMovie
    ? (latestContinueRecord ? '继续播放' : '立即播放')
    : latestContinueRecord
      ? (continueEpisode !== undefined ? `继续第 ${continueEpisode} 集` : '继续播放')
      : '播放第一集';
  const continuePositionLabel =
    latestContinueRecord && latestContinueRecord.positionMs > 0
      ? `上次播放到：${formatTime(latestContinueRecord.positionMs)}`
      : '';

  const targetParsed = continueTarget ? parseAnimeFilename(continueTarget.name) : undefined;
  const targetSeasonNum = targetParsed?.season ?? 1;
  const targetEpNum = targetParsed?.episode;
  const targetTmdbEp = findTmdbEpisode(enrichment?.episodesBySeason[targetSeasonNum], targetEpNum);
  const targetBgmEp = findBangumiEpisode(bangumiEpisodes, targetEpNum);
  const targetEpSummary = targetTmdbEp?.overview?.trim() || targetBgmEp?.summary?.trim() || '';
  const workSummary = enrichment?.overview?.trim() || work.subject?.summary?.trim() || '';
  const showFilesSection = !isMovie || work.files.length > 1;
  const synopsisText =
    !isMovie && targetEpNum !== undefined && targetEpSummary
      ? `「${displayTitle} · 第 ${targetSeasonNum} 季 · 第 ${targetEpNum} 集」${targetEpSummary}`
      : workSummary;

  const availableSeasons = useMemo(() => {
    const set = new Set<number>(seasonFiles.keys());
    if (enrichment?.seasons) {
      for (const s of enrichment.seasons) {
        if (s.seasonNumber > 0 || set.has(0)) set.add(s.seasonNumber);
      }
    }
    return [...set].sort((left, right) => left - right);
  }, [enrichment?.seasons, seasonFiles]);

  const activeRemoteEpisodes = enrichment?.episodesBySeason[selectedSeason] ?? [];
  const displayItems = useMemo(() => {
    if (!work.episodeBased) return work.files;
    if (availableSeasons.length <= 1) return work.files;
    return seasonFiles.get(selectedSeason) ?? [];
  }, [availableSeasons.length, seasonFiles, selectedSeason, work.episodeBased, work.files]);

  const watchedCount = work.files.filter(item => {
    const rec = historyById.get(item.id);
    return Boolean(rec && rec.durationMs > 0 && hasStartedPlayback(rec));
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
  const tmdbConfigured = hasTmdbCredentials(providerSettings);
  const providerSummary = enrichmentLoading
    ? '同步中…'
    : enrichment
      ? `已关联 · ${summarizeMetadataProviderSettings(providerSettings)}`
      : summarizeMetadataProviderSettings(providerSettings);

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
              posterUri={heroBackdropUri}
              customImageBaseUrl={providerSettings.tmdbImageBaseUrl}
              showFilename={false}
              hideFallbackGlyph
              thumbnailVisible={thumbnailVisible}
            />
          )}
        </ThumbnailVisibilityItem>
        <View
          pointerEvents="none"
          style={[
            StyleSheet.absoluteFill,
            {backgroundImage: `linear-gradient(180deg, rgba(0,0,0,0.06) 15%, rgba(0,0,0,0.42) 62%, ${theme.canvas} 100%)`},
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
                posterUri={heroPosterUri}
                customImageBaseUrl={providerSettings.tmdbImageBaseUrl}
                showFilename={false}
                defaultWorkCover={!heroPosterUri}
                workCoverKey={work.key}
                hideFallbackGlyph
                thumbnailVisible
              />
            </View>
          ) : null}
          <View style={detailStyles.heroMetaColumn}>
            {clearlogoUri ? (
              <Image
                source={{uri: clearlogoUri}}
                resizeMode="contain"
                onError={() => setClearlogoFailedUrl(clearlogoUri)}
                accessibilityLabel={displayTitle}
                style={detailStyles.clearlogoImage}
              />
            ) : (
              <>
                {originalTitle ? (
                  <Text numberOfLines={1} style={[detailStyles.originalTitle, {color: secondary}]}>
                    {originalTitle}
                  </Text>
                ) : null}
                <Text accessibilityRole="header" numberOfLines={2} style={[detailStyles.heroTitle, {color: foreground}]}>
                  {displayTitle}
                </Text>
              </>
            )}

            <View style={detailStyles.heroMetaLine}>
              {primaryScore !== null && primaryScore > 0 ? (
                <Text style={[detailStyles.heroScore, {color: foreground}]}>
                  ★ {primaryScore.toFixed(1)}
                </Text>
              ) : null}
              {[premiereText, originText, genreText].filter(Boolean).length > 0 ? (
                <Text numberOfLines={1} style={[detailStyles.heroMeta, {color: secondary}]}>
                  {[
                    primaryScore !== null && primaryScore > 0 ? '' : null,
                    premiereText,
                    originText,
                    genreText,
                  ]
                    .filter(Boolean)
                    .join(' · ')}
                </Text>
              ) : null}
              {contentRating ? (
                <View style={[detailStyles.contentRatingBadge, {borderColor: secondary}]}>
                  <Text style={[detailStyles.contentRatingText, {color: secondary}]}>
                    {contentRating}
                  </Text>
                </View>
              ) : null}
            </View>

            {specParts.length > 0 ? (
              <Text numberOfLines={1} style={[detailStyles.heroSpecs, {color: secondary}]}>
                {specParts.join(' · ')}
              </Text>
            ) : null}
          </View>
        </View>
      </View>

      <View style={[detailStyles.body, {paddingHorizontal: pageInset}]}>
        {work.files.length > 0 ? (
          <View style={detailStyles.ctaSection}>
            <View style={detailStyles.actionRow}>
              <PrimaryButton
                label={primaryLabel}
                symbolName="play.fill"
                accent={accent}
                labelColor={theme.onAccent}
                style={detailStyles.primaryCta}
                onPress={() => onPlayMedia(continueTarget, confirmedQueue, latestContinueRecord?.positionMs)}
              />
              {tmdbConfigured ? (
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="刷新 TMDB 与评分"
                  disabled={enrichmentLoading}
                  onPress={refreshEnrichment}
                  style={[detailStyles.actionCircle, !dark && detailStyles.actionCircleLight]}
                >
                  <OrvexGlassSurface style={StyleSheet.absoluteFill} />
                  {enrichmentLoading ? (
                    <ActivityIndicator size="small" color={foreground} />
                  ) : (
                    <OrvexSymbol
                      accessibilityElementsHidden
                      importantForAccessibility="no"
                      symbolName="arrow.clockwise"
                      pointSize={17}
                      weight={2}
                      tintHex={foreground}
                      style={detailStyles.actionCircleGlyph}
                    />
                  )}
                </Pressable>
              ) : null}
              {onSearchResources ? (
                <Pressable
                  testID="work-search-resources-btn"
                  accessibilityRole="button"
                  accessibilityLabel="搜索资源"
                  onPress={() => onSearchResources(work.title)}
                  style={[detailStyles.actionCircle, !dark && detailStyles.actionCircleLight]}
                >
                  <OrvexGlassSurface style={StyleSheet.absoluteFill} />
                  <OrvexSymbol
                    accessibilityElementsHidden
                    importantForAccessibility="no"
                    symbolName="magnifyingglass"
                    pointSize={18}
                    weight={2}
                    tintHex={foreground}
                    style={detailStyles.actionCircleGlyph}
                  />
                </Pressable>
              ) : null}
            </View>
            {continuePositionLabel ? (
              <Text style={[detailStyles.continueCaption, {color: secondary}]}>
                {continuePositionLabel}
              </Text>
            ) : null}
          </View>
        ) : null}

        {synopsisText ? (
          <Pressable onPress={() => setSummaryExpanded(value => !value)}>
            <Text
              numberOfLines={summaryExpanded ? undefined : 4}
              style={[detailStyles.summary, {color: secondary}]}
            >
              {synopsisText}
            </Text>
          </Pressable>
        ) : null}

        <RatingsBar ratings={ratings} dark={dark} foreground={foreground} secondary={secondary} />

        {enrichmentError ? (
          <Text style={[detailStyles.enrichmentNotice, {color: secondary}]}>
            {enrichmentError}
          </Text>
        ) : null}

        {showFilesSection ? (
          <>
            <SectionHeading
              title={work.episodeBased ? '剧集' : '文件'}
              action={`已看 ${watchedCount}/${work.files.length}`}
              foreground={foreground}
              secondary={secondary}
            />

            {work.episodeBased && availableSeasons.length > 1 ? (
          <ScrollView
            horizontal
            showsHorizontalScrollIndicator={false}
            contentContainerStyle={detailStyles.seasonPillsRow}
          >
            {availableSeasons.map(seasonNum => {
              const selected = seasonNum === selectedSeason;
              const label = seasonNum === 0 ? '特别篇' : `第 ${seasonNum} 季`;
              return (
                <Pressable
                  key={seasonNum}
                  accessibilityRole="button"
                  accessibilityState={{selected}}
                  onPress={() => setSelectedSeason(seasonNum)}
                  style={[
                    detailStyles.seasonPill,
                    {
                      backgroundColor: selected
                        ? accent
                        : theme.fillSecondary,
                    },
                  ]}
                >
                  <Text
                    style={[
                      detailStyles.seasonPillText,
                      {color: selected ? theme.onAccent : foreground},
                    ]}
                  >
                    {label}
                  </Text>
                </Pressable>
              );
            })}
          </ScrollView>
        ) : null}

        {displayItems.length > 0 ? (
          <View testID="work-episode-list" style={detailStyles.episodeGrid}>
            {displayItems.map(item => {
              const parsed = parseAnimeFilename(item.name);
              const epSeason = parsed.season ?? 1;
              const epNumber = parsed.episode;
              const tmdbEp = findTmdbEpisode(enrichment?.episodesBySeason[epSeason], epNumber);
              const bgmEp = findBangumiEpisode(bangumiEpisodes, epNumber);
              const localizedEpTitle = tmdbEp?.name || bgmEp?.nameCn || bgmEp?.name || '';
              const linkedSubject = getConfirmedAnimeSubject(item, metadataRecords);
              const rec = historyById.get(item.id);
              const progressRatio = rec && rec.durationMs > 0 ? playbackProgressRatio(rec) : 0;
              const watchedDone = Boolean(rec && isCompletedPlayback(rec));
              const remainingMs = rec && rec.durationMs > 0 ? Math.max(0, rec.durationMs - rec.positionMs) : 0;

              const titleText =
                epNumber !== undefined && localizedEpTitle
                  ? `${epNumber}. ${localizedEpTitle}`
                  : epNumber !== undefined
                    ? `第 ${epNumber} 集`
                    : linkedSubject
                      ? (linkedSubject.nameCn || linkedSubject.name)
                      : animeDisplayTitle(item.name);

              const subText = watchedDone
                ? '已看完'
                : remainingMs > 0
                  ? `剩余 ${formatTime(remainingMs)}`
                  : rec && rec.durationMs > 0
                    ? formatTime(rec.durationMs)
                    : tmdbEp?.runtimeMinutes
                      ? `${tmdbEp.runtimeMinutes} 分钟`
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
                          posterUri={tmdbEp?.stillUrl ?? undefined}
                          customImageBaseUrl={providerSettings.tmdbImageBaseUrl}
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
            ) : activeRemoteEpisodes.length > 0 ? (
              <View style={detailStyles.remoteSeasonNotice}>
                <Text style={[detailStyles.remoteSeasonNoticeText, {color: secondary}]}>
                  本季本地暂无已导入视频文件（TMDB 收录 {activeRemoteEpisodes.length} 集）。
                </Text>
              </View>
            ) : null}
          </>
        ) : null}

        {enrichment && enrichment.cast.length > 0 ? (
          <View style={detailStyles.castSection}>
            <SectionHeading
              title="演职人员"
              action={`${enrichment.cast.length} 位`}
              foreground={foreground}
              secondary={secondary}
            />
            <ScrollView
              horizontal
              showsHorizontalScrollIndicator={false}
              contentContainerStyle={detailStyles.castRow}
            >
              {enrichment.cast.map(member => (
                <View key={member.id} style={detailStyles.castCard}>
                  <View
                    style={[
                      detailStyles.castAvatar,
                      dark ? detailStyles.castAvatarDark : detailStyles.castAvatarLight,
                    ]}
                  >
                    {member.profileUrl ? (
                      <Image
                        source={{uri: member.profileUrl}}
                        resizeMode="cover"
                        style={StyleSheet.absoluteFill}
                      />
                    ) : (
                      <Text style={[detailStyles.castInitial, {color: secondary}]}>
                        {member.name.slice(0, 1)}
                      </Text>
                    )}
                  </View>
                  <Text numberOfLines={1} style={[detailStyles.castName, {color: foreground}]}>
                    {member.name}
                  </Text>
                  {member.character ? (
                    <Text numberOfLines={1} style={[detailStyles.castCharacter, {color: secondary}]}>
                      饰 {member.character}
                    </Text>
                  ) : null}
                </View>
              ))}
            </ScrollView>
          </View>
        ) : null}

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
          <GroupedRowDivider dark={dark} hasIcon />
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="配置 TMDB 与多平台评分数据源"
            disabled={!onOpenProviderSettings}
            onPress={() => onOpenProviderSettings?.()}
            style={detailStyles.infoRow}
          >
            <GroupedRowIcon symbolName="film" dark={dark} />
            <View style={detailStyles.infoLabelWrap}>
              <Text style={[detailStyles.infoLabel, {color: foreground}]}>TMDB 与多平台评分</Text>
            </View>
            <View style={detailStyles.infoRight}>
              <Text numberOfLines={1} style={[detailStyles.infoValue, {color: secondary}]}>
                {providerSummary}
              </Text>
              {onOpenProviderSettings ? (
                <OrvexSymbol
                  accessibilityElementsHidden
                  importantForAccessibility="no"
                  symbolName="chevron.right"
                  pointSize={13}
                  weight={2}
                  tintHex={theme.labelTertiary}
                  style={detailStyles.infoChevron}
                />
              ) : null}
            </View>
          </Pressable>
        </GroupedListV2>
      </View>
    </View>
  );
}

function RatingsBar({
  ratings,
  dark,
  foreground,
  secondary,
}: {
  ratings: ExternalRatings | undefined;
  dark: boolean;
  foreground: string;
  secondary: string;
}) {
  if (!ratings) return null;
  type RatingChip = {key: string; badge: string; badgeBg: string; badgeText: string; value: string};
  const chips: RatingChip[] = [];

  if (ratings.imdb) {
    chips.push({
      key: 'imdb',
      badge: 'IMDb',
      badgeBg: '#F5C518',
      badgeText: '#111111',
      value: ratings.imdb.score.toFixed(1),
    });
  }
  if (ratings.trakt) {
    chips.push({
      key: 'trakt',
      badge: 'Trakt',
      badgeBg: '#9F42C6',
      badgeText: '#FFFFFF',
      value: ratings.trakt.score.toFixed(1),
    });
  }
  if (ratings.rottenTomatoes?.criticsScore !== undefined) {
    chips.push({
      key: 'rt-critics',
      badge: '🍅',
      badgeBg: 'transparent',
      badgeText: foreground,
      value: `${ratings.rottenTomatoes.criticsScore}%`,
    });
  }
  if (ratings.rottenTomatoes?.audienceScore !== undefined) {
    chips.push({
      key: 'rt-audience',
      badge: '🍿',
      badgeBg: 'transparent',
      badgeText: foreground,
      value: `${ratings.rottenTomatoes.audienceScore}%`,
    });
  }
  if (ratings.metacritic) {
    chips.push({
      key: 'mc',
      badge: 'MC',
      badgeBg: '#66CC33',
      badgeText: '#0A1A06',
      value: String(ratings.metacritic.score),
    });
  }
  if (ratings.tmdb) {
    chips.push({
      key: 'tmdb',
      badge: 'TMDB',
      badgeBg: '#01B4E4',
      badgeText: '#FFFFFF',
      value: ratings.tmdb.score.toFixed(1),
    });
  }
  if (ratings.bangumi) {
    chips.push({
      key: 'bgm',
      badge: 'BGM',
      badgeBg: '#F09199',
      badgeText: '#FFFFFF',
      value: ratings.bangumi.score.toFixed(1),
    });
  }

  if (chips.length === 0) return null;

  return (
    <View testID="work-ratings-strip" style={detailStyles.ratingsBar}>
      {chips.map(chip => (
        <View
          key={chip.key}
          style={[
            detailStyles.ratingPill,
            dark ? detailStyles.ratingPillDark : detailStyles.ratingPillLight,
          ]}
        >
          {chip.badgeBg === 'transparent' ? (
            <Text style={detailStyles.ratingEmoji}>{chip.badge}</Text>
          ) : (
            <View style={[detailStyles.ratingBadge, {backgroundColor: chip.badgeBg}]}>
              <Text style={[detailStyles.ratingBadgeText, {color: chip.badgeText}]}>
                {chip.badge}
              </Text>
            </View>
          )}
          <Text style={[detailStyles.ratingScore, {color: foreground}]}>{chip.value}</Text>
        </View>
      ))}
      <Text style={[detailStyles.ratingSourceHint, {color: secondary}]}>多平台评分</Text>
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
    shadowColor: orvexLightPalette.label,
    shadowOpacity: 0.3,
    shadowRadius: 16,
    shadowOffset: {width: 0, height: 8},
  },
  heroMetaColumn: {flex: 1, minWidth: 0, gap: 6},
  clearlogoImage: {width: 260, maxWidth: '100%', height: 68, alignSelf: 'flex-start'},
  originalTitle: {...orvexType.caption, fontWeight: '600', letterSpacing: 1.2},
  heroTitle: {...orvexType.title1},
  heroMetaLine: {flexDirection: 'row', alignItems: 'center', flexWrap: 'wrap', gap: 6},
  heroScore: {...orvexType.footnote, fontWeight: '700'},
  heroMeta: {...orvexType.footnote, flexShrink: 1},
  heroSpecs: {...orvexType.caption},
  contentRatingBadge: {
    borderWidth: StyleSheet.hairlineWidth,
    borderRadius: orvexRadius.tick,
    paddingHorizontal: 5,
    paddingVertical: 1,
  },
  contentRatingText: {...orvexType.caption2, fontWeight: '700', letterSpacing: 0.4},
  body: {gap: 16},
  ctaSection: {gap: 6},
  actionRow: {flexDirection: 'row', alignItems: 'center', gap: 10},
  primaryCta: {flex: 1, justifyContent: 'center'},
  continueCaption: {...orvexType.caption, textAlign: 'center'},
  actionCircle: {width: 44, height: 44, borderRadius: orvexRadius.capsule, overflow: 'hidden', alignItems: 'center', justifyContent: 'center'},
  actionCircleLight: {
    backgroundColor: orvexLightPalette.surfaceElevated,
    borderWidth: StyleSheet.hairlineWidth,
    borderColor: orvexLightPalette.border,
  },
  actionCircleGlyph: {width: 19, height: 19},
  summary: {...orvexType.subhead, lineHeight: 22},
  ratingsBar: {flexDirection: 'row', alignItems: 'center', flexWrap: 'wrap', gap: 8},
  ratingPill: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 5,
    paddingHorizontal: 8,
    paddingVertical: 4,
    borderRadius: orvexRadius.xs,
  },
  ratingPillDark: {backgroundColor: orvexDarkPalette.fillSecondary},
  ratingPillLight: {backgroundColor: orvexLightPalette.fillSecondary},
  ratingBadge: {borderRadius: orvexRadius.tick, paddingHorizontal: 5, paddingVertical: 1},
  ratingBadgeText: {...orvexType.caption2, fontWeight: '700'},
  ratingEmoji: {...orvexType.footnote},
  ratingScore: {...orvexType.footnote, fontWeight: '700'},
  ratingSourceHint: {...orvexType.caption2},
  enrichmentNotice: {...orvexType.caption},
  seasonPillsRow: {gap: 8, paddingVertical: 2},
  seasonPill: {
    paddingHorizontal: 14,
    paddingVertical: 7,
    borderRadius: orvexRadius.capsule,
  },
  seasonPillText: {...orvexType.footnote, fontWeight: '600'},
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
    backgroundColor: orvexDarkPalette.mediaScrim,
    justifyContent: 'center',
  },
  watchedBadgeText: {...orvexType.caption2, fontWeight: '700', color: orvexDarkPalette.onMedia},
  episodeProgressTrack: {
    position: 'absolute',
    left: 8,
    right: 8,
    bottom: 8,
    height: 4,
    borderRadius: orvexRadius.hair,
    backgroundColor: orvexDarkPalette.border,
    overflow: 'hidden',
  },
  episodeProgressFill: {height: '100%', backgroundColor: orvexDarkPalette.onMedia, borderRadius: orvexRadius.hair},
  episodeTitle: {...orvexType.footnote, fontWeight: '600'},
  episodeCaption: {...orvexType.caption},
  remoteSeasonNotice: {paddingVertical: 12},
  remoteSeasonNoticeText: {...orvexType.footnote},
  castSection: {gap: 10},
  castRow: {gap: 14, paddingVertical: 2},
  castCard: {width: 84, alignItems: 'center', gap: 4},
  castAvatar: {
    width: 68,
    height: 68,
    borderRadius: orvexRadius.capsule,
    overflow: 'hidden',
    alignItems: 'center',
    justifyContent: 'center',
  },
  castAvatarDark: {backgroundColor: orvexDarkPalette.fillSecondary},
  castAvatarLight: {backgroundColor: orvexLightPalette.fillSecondary},
  castInitial: {...orvexType.headline},
  castName: {...orvexType.caption, fontWeight: '600', textAlign: 'center'},
  castCharacter: {...orvexType.caption2, textAlign: 'center'},
  infoRow: {minHeight: 52, paddingHorizontal: 16, paddingVertical: 10, flexDirection: 'row', alignItems: 'center', gap: 12},
  infoLabelWrap: {flex: 1, minWidth: 0},
  infoLabel: {...orvexType.callout},
  infoRight: {flexDirection: 'row', alignItems: 'center', gap: 6, flexShrink: 0},
  infoValue: {...orvexType.subhead, maxWidth: 180},
  infoChevron: {width: 14, height: 14},
});
