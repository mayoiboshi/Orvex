import React from 'react';
import {Pressable, StyleSheet, Text, View} from 'react-native';

import {animeDisplayTitle} from '../media/animeFilename';
import type {ImportedMedia} from '../media/libraryState';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {MediaCover} from './mediaComponents';
import {SurfaceCard} from './surfaces';
import {styles} from './styles';

export function MediaRow({
  media,
  dark = false,
  compactCover = false,
  historyCover = false,
  coverWidth,
  thumbnailVisible = false,
  foreground,
  secondary,
  subtitle,
  metaLine,
  titleOverride,
  actionLabel,
  progressFraction,
  progressColor,
  trailingActionLabel,
  onPress,
  onTrailingPress,
  metadataActionLabel,
  onMetadataPress,
  posterUri,
  defaultWorkCover = false,
  workCoverKey,
}: {
  media: ImportedMedia;
  dark?: boolean;
  compactCover?: boolean;
  historyCover?: boolean;
  coverWidth?: number;
  thumbnailVisible?: boolean;
  foreground: string;
  secondary: string;
  subtitle?: string;
  metaLine?: string;
  titleOverride?: string;
  actionLabel?: string;
  progressFraction?: number;
  progressColor?: string;
  trailingActionLabel?: string;
  onPress: () => void;
  onTrailingPress?: () => void;
  metadataActionLabel?: string;
  onMetadataPress?: () => void;
  posterUri?: string;
  defaultWorkCover?: boolean;
  workCoverKey?: string;
}) {
  return (
    <SurfaceCard dark={dark} style={styles.mediaRow}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={actionLabel ?? `播放 ${media.name}`}
        onPress={onPress}
        style={styles.mediaRowMain}
      >
        {compactCover ? (
          historyCover && coverWidth ? (
            <View style={[styles.historyPosterFrame, {width: coverWidth, height: coverWidth * 9 / 16}]}>
              <MediaCover media={media} dark={dark} compact landscapeWidth={coverWidth} thumbnailVisible={thumbnailVisible} posterUri={posterUri} />
              {progressFraction !== undefined && progressColor ? (
                <View
                  pointerEvents="none"
                  accessible
                  accessibilityRole="progressbar"
                  accessibilityLabel="播放进度"
                  accessibilityValue={{min: 0, max: 100, now: Math.round(progressFraction * 100)}}
                  style={styles.historyPosterProgressTrack}
                >
                  <View style={[styles.progressFill, {width: `${progressFraction * 100}%`, backgroundColor: progressColor}]} />
                </View>
              ) : null}
            </View>
          ) : (
            <MediaCover media={media} dark={dark} compact rowPoster thumbnailVisible={thumbnailVisible} posterUri={posterUri} defaultWorkCover={defaultWorkCover} workCoverKey={workCoverKey} />
          )
        ) : (
          <View style={styles.mediaRowIcon}>
            <OrvexSymbol
              accessibilityElementsHidden
              importantForAccessibility="no"
              symbolName="play.rectangle.on.rectangle"
              pointSize={34}
              weight={1}
              tintHex={foreground}
              style={styles.emptyGlyph}
            />
          </View>
        )}
        <View style={styles.mediaRowCopy}>
          <Text accessibilityLabel={media.name} numberOfLines={1} style={[styles.cardTitleSmall, {color: foreground}]}>
            {titleOverride ?? animeDisplayTitle(media.name)}
          </Text>
          <Text numberOfLines={1} style={[styles.bodyText, {color: secondary}]}>
            {subtitle ?? `导入于 ${new Date(media.importedAtMs).toLocaleDateString()}`}
          </Text>
          {metaLine ? (
            <Text numberOfLines={1} style={[styles.bodyText, {color: secondary}]}>
              {metaLine}
            </Text>
          ) : null}
          {!historyCover && progressFraction !== undefined && progressColor ? (
            <View
              accessibilityRole="progressbar"
              accessibilityLabel="播放进度"
              accessibilityValue={{min: 0, max: 100, now: Math.round(progressFraction * 100)}}
              style={styles.historyProgressTrack}
            >
              <View style={[styles.progressFill, {width: `${progressFraction * 100}%`, backgroundColor: progressColor}]} />
            </View>
          ) : null}
        </View>
        {!trailingActionLabel ? (
          <Text style={[styles.mediaRowAction, {color: foreground}]}>›</Text>
        ) : null}
      </Pressable>
      {trailingActionLabel && onTrailingPress ? (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={trailingActionLabel}
          accessibilityHint={`播放 ${media.name}`}
          onPress={onTrailingPress}
          style={styles.mediaRowPlaybackButton}
        >
          <OrvexGlassSurface style={StyleSheet.absoluteFill} />
          <OrvexSymbol
            accessibilityElementsHidden
            importantForAccessibility="no"
            symbolName="play.fill"
            pointSize={14}
            weight={2}
            tintHex={progressColor ?? foreground}
            style={styles.mediaRowPlaybackSymbol}
          />
          <Text
            numberOfLines={1}
            style={[
              styles.mediaRowPlaybackLabel,
              {color: progressColor ?? foreground},
            ]}
          >
            {trailingActionLabel}
          </Text>
        </Pressable>
      ) : null}
      {metadataActionLabel && onMetadataPress ? (
        <Pressable accessibilityRole="button" accessibilityLabel={metadataActionLabel} accessibilityHint="查看或更正 Bangumi 资料；按提示范围应用" onPress={onMetadataPress} style={styles.mediaRowPlaybackButton}>
          <OrvexGlassSurface style={StyleSheet.absoluteFill} />
          <Text style={[styles.mediaRowPlaybackLabel, {color: foreground}]}>{metadataActionLabel}</Text>
        </Pressable>
      ) : null}
    </SurfaceCard>
  );
}
