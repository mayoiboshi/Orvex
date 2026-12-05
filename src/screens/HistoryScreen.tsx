import React from 'react';
import {Pressable, StyleSheet, Text, View} from 'react-native';

import {animeDisplayTitle} from '../media/animeFilename';
import {formatTime} from '../media/displayFormat';
import {
  isContinuingPlayback,
  playbackProgressRatio,
  type ImportedMedia,
  type LibraryStateV1,
} from '../media/libraryState';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {
  ThumbnailVisibilityItem,
  ThumbnailVisibilityViewport,
} from '../native/thumbnailVisibility';
import {getOrvexTheme, orvexDarkPalette, orvexRadius, orvexType} from '../ui/designTokens';
import {MediaCover, PrimaryButton} from '../ui/mediaComponents';
import {SurfaceCard} from '../ui/surfaces';
import {styles} from '../ui/styles';
import {GroupedListV2, GroupedRowDivider} from '../ui/V2Chrome';

export function HistoryPage({
  dark,
  foreground,
  secondary,
  accent,
  wide = false,
  onOpenLibrary,
  media,
  history,
  onPlayMedia,
  onRemoveHistoryItem,
  libraryReady,
}: {
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  width: number;
  wide?: boolean;
  onOpenLibrary: () => void;
  media: ImportedMedia[];
  history: LibraryStateV1['history'];
  onPlayMedia: (media: ImportedMedia, startPositionMs: number) => void;
  onRemoveHistoryItem?: (mediaId: string) => void;
  libraryReady: boolean;
}) {
  const theme = getOrvexTheme(dark);
  const thumbWidth = wide ? 160 : 112;
  const mediaById = new Map(media.map(item => [item.id, item]));
  const rows = history.flatMap(record => {
    const item = mediaById.get(record.mediaId);
    return item ? [{item, record}] : [];
  });

  const groups: Array<{label: string; items: typeof rows}> = [];
  const groupIndex = new Map<string, number>();
  for (const row of rows) {
    const label = formatHistoryDayLabel(row.record.updatedAtMs);
    const existing = groupIndex.get(label);
    if (existing !== undefined) {
      groups[existing].items.push(row);
    } else {
      groupIndex.set(label, groups.length);
      groups.push({label, items: [row]});
    }
  }

  return (
    <View style={styles.pageBody}>
      {rows.length > 0 ? (
        <ThumbnailVisibilityViewport style={historyStyles.groupsWrap}>
          {groups.map(group => (
            <View key={group.label} style={historyStyles.groupSection}>
              <Text style={[historyStyles.groupTitle, {color: secondary}]}>{group.label}</Text>
              <GroupedListV2 dark={dark}>
                {group.items.map(({item, record}, index) => {
                  const canContinue = isContinuingPlayback(record);
                  const startPositionMs = canContinue ? record.positionMs : 0;
                  const actionLabel = canContinue ? '继续播放' : '从头播放';
                  const ratio = playbackProgressRatio(record);
                  const watchedText = record.completed
                    ? '已看完'
                    : `已观看 ${formatTime(record.positionMs)} / ${formatTime(record.durationMs)}`;
                  const statusText = item.available === false
                    ? `文件夹不可用 · ${watchedText}`
                    : watchedText;
                  return (
                    <React.Fragment key={record.mediaId}>
                      {index > 0 ? <GroupedRowDivider dark={dark} hasIcon={false} /> : null}
                      <ThumbnailVisibilityItem itemKey={item.id}>
                        {thumbnailVisible => (
                          <Pressable
                            accessibilityRole="button"
                            accessibilityLabel={`播放 ${item.name}`}
                            onPress={() => onPlayMedia(item, startPositionMs)}
                            style={historyStyles.row}
                          >
                            <View style={[historyStyles.thumbWrap, {width: thumbWidth}]}>
                              <MediaCover
                                media={item}
                                dark={dark}
                                compact={false}
                                backdrop
                                showFilename={false}
                                thumbnailVisible={thumbnailVisible}
                              />
                              {ratio > 0.01 ? (
                                <View style={historyStyles.thumbProgressTrack}>
                                  <View style={[historyStyles.thumbProgressFill, {width: `${Math.round(ratio * 100)}%`}]} />
                                </View>
                              ) : null}
                            </View>
                            <View style={historyStyles.copy}>
                              <Text numberOfLines={1} style={[historyStyles.rowTitle, {color: foreground}]}>
                                {animeDisplayTitle(item.name)}
                              </Text>
                              <Text numberOfLines={1} style={[historyStyles.rowSub, {color: secondary}]}>
                                {statusText}
                              </Text>
                              <Text numberOfLines={1} style={[historyStyles.rowTime, {color: theme.labelSecondary}]}>
                                {formatHistoryClock(record.updatedAtMs)}
                              </Text>
                            </View>
                            {onRemoveHistoryItem ? (
                              <Pressable
                                accessibilityRole="button"
                                accessibilityLabel={`移除观看记录 ${animeDisplayTitle(item.name)}`}
                                onPress={() => onRemoveHistoryItem(item.id)}
                                style={historyStyles.trailingAction}
                              >
                                <OrvexSymbol
                                  accessibilityElementsHidden
                                  importantForAccessibility="no"
                                  symbolName="xmark.circle"
                                  pointSize={16}
                                  weight={1}
                                  tintHex={theme.labelSecondary}
                                  style={historyStyles.deleteIcon}
                                />
                              </Pressable>
                            ) : null}
                            <Pressable
                              accessibilityRole="button"
                              accessibilityLabel={actionLabel}
                              onPress={() => onPlayMedia(item, startPositionMs)}
                              style={historyStyles.trailingAction}
                            >
                              <OrvexSymbol
                                accessibilityElementsHidden
                                importantForAccessibility="no"
                                symbolName="chevron.right"
                                pointSize={14}
                                weight={2}
                                tintHex={theme.labelTertiary}
                                style={historyStyles.chevron}
                              />
                            </Pressable>
                          </Pressable>
                        )}
                      </ThumbnailVisibilityItem>
                    </React.Fragment>
                  );
                })}
              </GroupedListV2>
            </View>
          ))}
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
          <PrimaryButton
            label="前往媒体库"
            accent={accent}
            labelColor={theme.onAccent}
            onPress={onOpenLibrary}
          />
        </SurfaceCard>
      )}
    </View>
  );
}

function formatHistoryDayLabel(timestampMs: number): string {
  if (!Number.isFinite(timestampMs)) return '较早';
  const date = new Date(timestampMs);
  if (!Number.isFinite(date.getTime())) return '较早';
  const now = new Date();
  const todayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
  const yesterdayStart = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1).getTime();
  const dateStart = new Date(date.getFullYear(), date.getMonth(), date.getDate()).getTime();
  if (dateStart === todayStart) return '今天';
  if (dateStart === yesterdayStart) return '昨天';
  return date.toLocaleDateString();
}

function formatHistoryClock(timestampMs: number): string {
  if (!Number.isFinite(timestampMs)) return '';
  const date = new Date(timestampMs);
  if (!Number.isFinite(date.getTime())) return '';
  return date.toLocaleTimeString(undefined, {hour: '2-digit', minute: '2-digit'});
}

const historyStyles = StyleSheet.create({
  groupsWrap: {gap: 20},
  groupSection: {gap: 8},
  groupTitle: {...orvexType.footnote, fontWeight: '600', paddingLeft: 4},
  row: {
    flexDirection: 'row',
    alignItems: 'center',
    gap: 12,
    paddingHorizontal: 16,
    paddingVertical: 12,
    minHeight: 76,
  },
  thumbWrap: {
    aspectRatio: 16 / 9,
    borderRadius: orvexRadius.s,
    overflow: 'hidden',
    position: 'relative',
    flexShrink: 0,
  },
  thumbProgressTrack: {
    position: 'absolute',
    left: 6,
    right: 6,
    bottom: 6,
    height: 3,
    borderRadius: orvexRadius.hair,
    backgroundColor: orvexDarkPalette.border,
    overflow: 'hidden',
  },
  thumbProgressFill: {height: '100%', backgroundColor: orvexDarkPalette.onMedia, borderRadius: orvexRadius.hair},
  copy: {flex: 1, minWidth: 0, gap: 3},
  rowTitle: {...orvexType.subhead, fontWeight: '600'},
  rowSub: {...orvexType.footnote},
  rowTime: {...orvexType.caption},
  trailingAction: {
    minWidth: 32,
    minHeight: 44,
    alignItems: 'flex-end',
    justifyContent: 'center',
    flexShrink: 0,
  },
  chevron: {width: 14, height: 14},
  deleteIcon: {width: 16, height: 16},
});
