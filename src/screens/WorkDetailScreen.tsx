import React from 'react';
import {Pressable, StyleSheet, Text, View} from 'react-native';

import {parseAnimeFilename} from '../media/animeFilename';
import type {ImportedMedia} from '../media/libraryState';
import type {AnimeMetadataRecord} from '../metadata/animeModels';
import {
  allowedBangumiPosterUrl,
  getConfirmedAnimeSubject,
  type AnimeLibraryWork,
} from '../metadata/metadataLibrary';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {
  ThumbnailVisibilityItem,
  ThumbnailVisibilityViewport,
} from '../native/thumbnailVisibility';
import {PrimaryButton, SectionHeading} from '../ui/mediaComponents';
import {MediaRow} from '../ui/MediaRow';
import {SurfaceCard} from '../ui/surfaces';
import {styles} from '../ui/styles';

export function WorkDetailPage({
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
        </View>
      ))}
    </View>
  );
}
