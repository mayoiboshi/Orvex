import React, {useEffect, useState} from 'react';
import {Image, Pressable, StyleSheet, Text, View} from 'react-native';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {OrvexThumbnail} from '../native/OrvexThumbnail';
import {OrvexSymbol} from '../native/OrvexSymbol';
import type {ImportedMedia} from '../media/libraryState';
import {animeDisplayTitle} from '../media/animeFilename';
import {allowedMetadataImageUrl} from '../metadata/metadataLibrary';
import {orvexLightPalette} from './designTokens';
import {styles} from './styles';
import {LibraryWorkArtwork} from './LibraryWorkArtwork';

export function MediaCover({media, dark, compact, backdrop = false, feature = false, featurePosterWidth, poster = false, posterWidth, showFilename = true, rowPoster = false, landscapeWidth, thumbnailVisible = false, posterUri, customImageBaseUrl, defaultWorkCover = false, workCoverKey, hideFallbackGlyph = false}: {media: ImportedMedia; dark: boolean; compact: boolean; backdrop?: boolean; feature?: boolean; featurePosterWidth?: number; poster?: boolean; posterWidth?: number; showFilename?: boolean; rowPoster?: boolean; landscapeWidth?: number; thumbnailVisible?: boolean; posterUri?: string; customImageBaseUrl?: string; defaultWorkCover?: boolean; workCoverKey?: string; hideFallbackGlyph?: boolean}) {
  const [readyMediaId, setReadyMediaId] = useState<string | null>(null);
  const [failedPosterUri, setFailedPosterUri] = useState<string | null>(null);
  const allowedPoster = defaultWorkCover ? null : allowedMetadataImageUrl(posterUri ?? null, customImageBaseUrl);
  useEffect(() => setReadyMediaId(null), [media.id, media.relativePath, media.fileGrant, media.fileIdentity, media.folderGrant, media.folderPath, thumbnailVisible]);
  useEffect(() => setFailedPosterUri(null), [allowedPoster]);
  const hash = [...media.id].reduce((value, character) => value + character.charCodeAt(0), 0);
  const coverColors = dark
    ? ['#23364D', '#34334F', '#27443F', '#45364B']
    : ['#E1EAF3', '#E8E4F2', '#DDEBE6', '#ECE1E2'];
  const backgroundColor = coverColors[hash % coverColors.length];
  const symbolName = media.name.toLocaleUpperCase().endsWith('.MP3')
    ? 'music.note'
    : 'play.fill';
  const glyphSize = compact ? 18 : 24;
  const thumbnailReady = !defaultWorkCover && thumbnailVisible && readyMediaId === media.id;
  const remotePosterVisible = Boolean(thumbnailVisible && allowedPoster && failedPosterUri !== allowedPoster);
  return (
    <View testID={rowPoster ? 'library-row-poster' : undefined} style={[styles.mediaCover, compact ? styles.mediaCoverCompact : undefined, feature ? styles.mediaCoverFeature : undefined, feature && featurePosterWidth ? {width: featurePosterWidth, height: Math.round(featurePosterWidth * 1.5)} : undefined, poster ? styles.mediaCoverPoster : undefined, posterWidth ? {width: posterWidth, height: Math.round(posterWidth * 1.5)} : undefined, rowPoster ? styles.mediaCoverRowPoster : undefined, landscapeWidth ? [styles.mediaCoverLandscape, {width: landscapeWidth, height: landscapeWidth * 9 / 16}] : undefined, {backgroundColor}, backdrop && styles.mediaCoverBackdrop]}>
      {defaultWorkCover ? <LibraryWorkArtwork workKey={workCoverKey ?? media.id} compact={compact} /> : null}
      {!defaultWorkCover ? <OrvexThumbnail
        pointerEvents="none"
        mediaId={media.id}
        relativePath={media.relativePath}
        folderGrant={media.folderGrant}
        folderPath={media.folderPath}
        fileGrant={media.fileGrant}
        fileIdentity={media.fileIdentity}
        visible={thumbnailVisible}
        style={StyleSheet.absoluteFill}
        onThumbnailReady={readyId => setReadyMediaId(readyId)}
      /> : null}
      {remotePosterVisible && allowedPoster ? <Image source={{uri: allowedPoster}} resizeMode="cover" onError={() => setFailedPosterUri(allowedPoster)} style={StyleSheet.absoluteFill} /> : null}
      {!hideFallbackGlyph && !defaultWorkCover && !thumbnailReady && !remotePosterVisible ? (
      <OrvexSymbol
        accessibilityElementsHidden
        importantForAccessibility="no"
        symbolName={symbolName}
        pointSize={glyphSize}
        weight={2}
        tintHex="#58708F"
        style={[styles.mediaCoverGlyph, compact ? styles.mediaCoverGlyphCompact : undefined]}
      />
      ) : null}
      {!defaultWorkCover && showFilename && !remotePosterVisible && !landscapeWidth && !thumbnailReady ? (
      <Text numberOfLines={compact ? 1 : 2} style={[styles.mediaCoverName, compact ? styles.mediaCoverNameCompact : undefined, dark ? styles.mediaCoverNameDark : styles.mediaCoverNameLight]}>
        {animeDisplayTitle(media.name)}
      </Text>
      ) : null}
    </View>
  );
}

export function SectionHeading({
  title,
  action,
  foreground,
  secondary,
  accent,
  onAction,
  compactHome = false,
}: {
  title: string;
  action: string;
  foreground: string;
  secondary: string;
  accent?: string;
  onAction?: () => void;
  compactHome?: boolean;
}) {
  return (
    <View style={[styles.sectionHeading, compactHome && styles.homeSectionHeading]}>
      <Text accessibilityRole="header" style={[styles.sectionTitle, compactHome && styles.sectionTitleHomeWide, { color: foreground }]}>{title}</Text>
      {onAction ? (
        <Pressable accessibilityRole="button" onPress={onAction} style={styles.sectionActionHitArea}>
          <Text style={[styles.sectionAction, compactHome && styles.sectionActionHomeWide, { color: accent ?? orvexLightPalette.accent }]}>
            {action}
          </Text>
        </Pressable>
      ) : (
        <Text style={[styles.sectionAction, compactHome && styles.sectionActionHomeWide, { color: secondary }]}>
          {action}
        </Text>
      )}
    </View>
  );
}

export function GlassCard({
  dark,
  style,
  contentStyle,
  children,
}: {
  dark: boolean;
  style?: object;
  contentStyle?: object;
  children: React.ReactNode;
}) {
  return (
    <View
      style={[
        styles.glassCard,
        dark ? styles.glassCardDark : styles.glassCardLight,
        style,
      ]}
    >
      <OrvexGlassSurface style={StyleSheet.absoluteFill} />
      <View style={[styles.cardContent, contentStyle]}>{children}</View>
    </View>
  );
}

export function PrimaryButton({
  label,
  symbolName,
  accent,
  labelColor,
  style,
  onPress,
}: {
  label: string;
  symbolName?: string;
  accent: string;
  labelColor?: string;
  style?: object;
  onPress: () => void;
}) {
  const foreground = labelColor ?? orvexLightPalette.onAccent;
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={label}
      onPress={() => onPress()}
      style={[styles.primaryButton, { backgroundColor: accent }, style]}
    >
      {symbolName ? (
        <OrvexSymbol
          accessibilityElementsHidden
          importantForAccessibility="no"
          symbolName={symbolName}
          pointSize={17}
          weight={2}
          tintHex={foreground}
          style={styles.primaryButtonSymbol}
        />
      ) : null}
      <Text style={[styles.primaryButtonLabel, { color: foreground }]}>{label}</Text>
    </Pressable>
  );
}
