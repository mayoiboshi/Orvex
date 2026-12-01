import React from 'react';
import {Pressable, StyleSheet, Text, View} from 'react-native';

import {animeDisplayTitle} from '../media/animeFilename';
import {formatTime} from '../media/displayFormat';
import type {ImportedMedia} from '../media/libraryState';
import {useMiniPlaybackFrame} from '../media/miniPlaybackStore';
import {toggleDLNACastPlayPause, useDLNACastState} from '../cast/dlnaCastBridge';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {OrvexThumbnail} from '../native/OrvexThumbnail';
import {getOrvexTheme} from '../ui/designTokens';
import {GlassCard} from '../ui/mediaComponents';
import {styles} from '../ui/styles';

export function MiniPlayerCard({
  media,
  dark,
  foreground,
  secondary,
  accent,
  sessionId,
  onExpand,
  onTogglePlayback,
  onClose,
}: {
  media: ImportedMedia;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  sessionId: string | null;
  onExpand: () => void;
  onTogglePlayback: () => void;
  onClose: () => void;
}) {
  const frame = useMiniPlaybackFrame(sessionId);
  const cast = useDLNACastState();
  const castMatched = cast.active && (!cast.sessionId || !sessionId || cast.sessionId === sessionId);
  const playing = castMatched ? cast.state === 'playing' : frame?.isPlaying === true;
  const positionMs = Math.max(0, (castMatched && cast.positionMs > 0 ? cast.positionMs : frame?.positionMs) ?? 0);
  const durationMs = Math.max(0, (castMatched && cast.durationMs > 0 ? cast.durationMs : frame?.durationMs) ?? 0);
  const status = castMatched && cast.deviceName
    ? `投屏至 ${cast.deviceName} · ${cast.state === 'paused' ? '已暂停' : cast.state === 'connecting' ? '正在连接' : '正在播放'}`
    : frame?.type === 'error'
      ? '暂不可播放'
      : frame?.type === 'ended'
        ? '已播放完毕'
        : frame === null
          ? '正在打开'
          : playing
            ? '正在播放'
            : '已暂停';
  const progress = durationMs > 0
    ? Math.min(1, Math.max(0, positionMs / durationMs))
    : 0;
  return (
    <GlassCard dark={dark} style={styles.miniPlayerCard} contentStyle={styles.miniPlayerContent}>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={`展开播放器 ${animeDisplayTitle(media.name)}`}
        onPress={onExpand}
        style={styles.miniPlayerMain}
      >
        <View style={[styles.miniPlayerArtwork, {backgroundColor: getOrvexTheme(dark).artworkPlaceholder}]}>
          <OrvexSymbol
            accessibilityElementsHidden
            importantForAccessibility="no"
            symbolName="play.fill"
            pointSize={16}
            weight={2}
            tintHex={accent}
            style={styles.miniPlayerArtworkGlyph}
          />
          <OrvexThumbnail
            pointerEvents="none"
            mediaId={media.id}
            relativePath={media.relativePath}
            fileGrant={media.fileGrant}
            fileIdentity={media.fileIdentity}
            folderGrant={media.folderGrant}
            folderPath={media.folderPath}
            visible
            style={StyleSheet.absoluteFill}
          />
        </View>
        <View style={styles.miniPlayerCopy}>
          <Text numberOfLines={1} style={[styles.miniPlayerTitle, {color: foreground}]}>
            {animeDisplayTitle(media.name)}
          </Text>
          <Text testID="mini-player-status" numberOfLines={1} style={[styles.miniPlayerStatus, {color: secondary}]}>
            {status} · {formatTime(positionMs)}{durationMs > 0 ? ` / ${formatTime(durationMs)}` : ''}
          </Text>
        </View>
      </Pressable>
      <Pressable
        accessibilityRole="button"
        accessibilityLabel={playing ? '暂停视频' : '继续播放'}
        accessibilityState={{disabled: !castMatched && (frame === null || frame?.type === 'error')}}
        disabled={!castMatched && (frame === null || frame?.type === 'error')}
        onPress={castMatched ? () => { toggleDLNACastPlayPause().catch(() => undefined); } : onTogglePlayback}
        style={styles.miniPlayerTransport}
      >
        <OrvexSymbol
          accessibilityElementsHidden
          importantForAccessibility="no"
          symbolName={playing ? 'pause.fill' : 'play.fill'}
          pointSize={19}
          weight={2}
          tintHex={foreground}
          style={styles.miniPlayerTransportGlyph}
        />
      </Pressable>
      <Pressable accessibilityRole="button" accessibilityLabel="关闭迷你播放器" onPress={onClose} style={styles.miniPlayerTransport}>
        <OrvexSymbol accessibilityElementsHidden importantForAccessibility="no" symbolName="xmark" pointSize={17} weight={2} tintHex={secondary} style={styles.miniPlayerTransportGlyph} />
      </Pressable>
      <View style={styles.miniPlayerProgressTrack}>
        <View style={[styles.miniPlayerProgressFill, {width: `${progress * 100}%`, backgroundColor: accent}]} />
      </View>
    </GlassCard>
  );
}
