import React from 'react';
import {Text, View} from 'react-native';

import {formatTime} from '../media/displayFormat';
import {
  isContinuingPlayback,
  type ImportedMedia,
  type LibraryStateV1,
} from '../media/libraryState';
import {
  ThumbnailVisibilityItem,
  ThumbnailVisibilityViewport,
} from '../native/thumbnailVisibility';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {PrimaryButton, SectionHeading} from '../ui/mediaComponents';
import {MediaRow} from '../ui/MediaRow';
import {SurfaceCard} from '../ui/surfaces';
import {styles} from '../ui/styles';

export function HistoryPage({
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
  const mediaById = new Map(media.map(item => [item.id, item]));
  const rows = history.flatMap(record => {
    const item = mediaById.get(record.mediaId);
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
