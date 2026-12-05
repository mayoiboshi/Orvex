import React, {useEffect, useMemo, useRef, useState} from 'react';
import {
  ActivityIndicator,
  Image,
  Modal,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import {useSafeAreaInsets} from 'react-native-safe-area-context';
import {formatTime} from '../media/displayFormat';
import type {ImportedMedia} from '../media/libraryState';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {orvexDarkPalette, orvexLightPalette, orvexRadius, orvexType} from '../ui/designTokens';
import type {EmbyJellyfinClient} from './embyJellyfinClient';
import type {MediaServerConfig, RemoteMediaItem} from './mediaServerTypes';
import {remoteMediaItemToImportedMedia} from './remotePlaybackSync';

type Props = {
  visible: boolean;
  item: RemoteMediaItem | null;
  server: MediaServerConfig | null;
  client: EmbyJellyfinClient;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  onClose: () => void;
  onPlayRemote: (
    media: ImportedMedia,
    positionMs: number,
    queue?: ImportedMedia[],
    queueIndex?: number,
  ) => void;
};

export function RemoteWorkDetailModal({
  visible,
  item,
  server,
  client,
  dark,
  foreground,
  secondary,
  accent,
  onClose,
  onPlayRemote,
}: Props) {
  const insets = useSafeAreaInsets();
  const [detailItem, setDetailItem] = useState<RemoteMediaItem | null>(item);
  const [episodes, setEpisodes] = useState<RemoteMediaItem[]>([]);
  const [loadingEpisodes, setLoadingEpisodes] = useState(false);
  const [startingPlayback, setStartingPlayback] = useState(false);
  const [errorMessage, setErrorMessage] = useState('');
  const mountedRef = useRef(true);

  useEffect(() => {
    mountedRef.current = true;
    return () => {
      mountedRef.current = false;
    };
  }, []);

  useEffect(() => {
    setDetailItem(item);
    setEpisodes([]);
    setErrorMessage('');
    if (!visible || !item || !server) return;

    const controller = new AbortController();
    let active = true;

    if (item.itemType === 'Series') {
      setLoadingEpisodes(true);
      Promise.all([
        client.getItemDetail(server, item.itemId, controller.signal).catch(() => item),
        client.getShowEpisodes(server, item.itemId, controller.signal),
      ])
        .then(([fresh, eps]) => {
          if (!active || !mountedRef.current || controller.signal.aborted) return;
          setDetailItem(fresh);
          setEpisodes(eps);
        })
        .catch(error => {
          if (!active || !mountedRef.current || controller.signal.aborted) return;
          setErrorMessage(error instanceof Error ? error.message : '读取远端分集列表失败。');
        })
        .finally(() => {
          if (active && mountedRef.current) setLoadingEpisodes(false);
        });
    } else {
      client
        .getItemDetail(server, item.itemId, controller.signal)
        .then(fresh => {
          if (!active || !mountedRef.current || controller.signal.aborted) return;
          setDetailItem(fresh);
        })
        .catch(() => undefined);
    }

    return () => {
      active = false;
      controller.abort();
    };
  }, [visible, item, server, client]);

  const activeItem = detailItem ?? item;
  const targetResumeEpisode = useMemo(() => {
    if (!activeItem || activeItem.itemType !== 'Series') return activeItem;
    if (episodes.length === 0) return null;
    return (
      episodes.find(ep => ep.positionMs > 0 && !ep.played) ??
      episodes.find(ep => !ep.played) ??
      episodes[0]
    );
  }, [activeItem, episodes]);

  async function startPlay(target: RemoteMediaItem | null) {
    if (!target || !server || startingPlayback) return;
    setStartingPlayback(true);
    setErrorMessage('');
    try {
      const fresh = await client.getItemDetail(server, target.itemId).catch(() => target);
      if (!mountedRef.current) return;
      const playable = remoteMediaItemToImportedMedia(fresh);
      if (!playable) {
        setErrorMessage('该条目缺少可用的原画直链。');
        return;
      }
      const queueItems = episodes
        .map(ep => (ep.itemId === fresh.itemId ? playable : remoteMediaItemToImportedMedia(ep)))
        .filter((entry): entry is ImportedMedia => entry !== null);
      const queueIndex = queueItems.findIndex(entry => entry.id === playable.id);
      const hasQueue = queueItems.length > 1 && queueIndex >= 0;
      onClose();
      onPlayRemote(
        playable,
        fresh.played ? 0 : fresh.positionMs,
        hasQueue ? queueItems : undefined,
        hasQueue ? queueIndex : undefined,
      );
    } finally {
      if (mountedRef.current) setStartingPlayback(false);
    }
  }

  if (!activeItem) return null;

  const heroUri = activeItem.backdropUrl ?? activeItem.posterUrl;
  const primaryLabel =
    activeItem.itemType === 'Series'
      ? targetResumeEpisode
        ? targetResumeEpisode.positionMs > 0 && !targetResumeEpisode.played
          ? `继续第 ${targetResumeEpisode.episodeNumber ?? ''} 集`
          : `播放第 ${targetResumeEpisode.episodeNumber ?? 1} 集`
        : '暂无可播剧集'
      : activeItem.positionMs > 0 && !activeItem.played
        ? '继续播放'
        : '立即播放';

  const specParts = [
    activeItem.kind === 'emby' ? 'Emby' : 'Jellyfin',
    activeItem.serverName,
    activeItem.productionYear ? String(activeItem.productionYear) : null,
    activeItem.communityRating ? `★ ${activeItem.communityRating.toFixed(1)}` : null,
    activeItem.durationMs > 0 ? formatTime(activeItem.durationMs) : null,
  ].filter(Boolean);

  return (
    <Modal
      animationType="slide"
      presentationStyle="pageSheet"
      visible={visible}
      onRequestClose={onClose}
    >
      <View
        testID="remote-work-detail-modal"
        style={[
          styles.root,
          dark ? styles.rootDark : styles.rootLight,
          {paddingBottom: Math.max(insets.bottom, 12)},
        ]}
      >
        <OrvexGlassSurface style={StyleSheet.absoluteFill} />
        <View style={[styles.header, {paddingTop: Math.max(insets.top, 12)}]}>
          <Text numberOfLines={1} style={[styles.headerBadge, {color: secondary}]}>
            {activeItem.kind === 'emby' ? 'Emby 媒体库' : 'Jellyfin 媒体库'}
          </Text>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="关闭远端作品详情"
            onPress={onClose}
            style={styles.doneBtn}
          >
            <Text style={[styles.doneText, {color: accent}]}>完成</Text>
          </Pressable>
        </View>

        <ScrollView contentContainerStyle={styles.content}>
          {heroUri ? (
            <Image source={{uri: heroUri}} style={styles.heroImage} />
          ) : null}

          <View style={styles.titleBlock}>
            <Text style={[styles.title, {color: foreground}]}>
              {activeItem.seriesName && activeItem.itemType === 'Episode'
                ? `${activeItem.seriesName} · ${activeItem.name}`
                : activeItem.name}
            </Text>
            <Text style={[styles.caption, {color: secondary}]}>{specParts.join(' · ')}</Text>
          </View>

          <Pressable
            accessibilityRole="button"
            accessibilityLabel={primaryLabel}
            disabled={startingPlayback || !targetResumeEpisode}
            onPress={() => {
              startPlay(targetResumeEpisode).catch(() => undefined);
            }}
            style={[
              styles.playButton,
              {backgroundColor: accent},
              (!targetResumeEpisode || startingPlayback) ? styles.playDisabled : null,
            ]}
          >
            {startingPlayback ? (
              <ActivityIndicator color="#FFFFFF" />
            ) : (
              <Text style={styles.playText}>{`▶ ${primaryLabel}`}</Text>
            )}
          </Pressable>

          {activeItem.overview ? (
            <Text style={[styles.overview, {color: foreground}]}>{activeItem.overview}</Text>
          ) : null}

          {targetResumeEpisode &&
          (targetResumeEpisode.audioStreams.length > 0 ||
            targetResumeEpisode.subtitleStreams.length > 0) ? (
            <View style={[styles.card, dark ? styles.cardDark : styles.cardLight]}>
              <Text style={[styles.sectionTitle, {color: foreground}]}>流媒体轨道</Text>
              {targetResumeEpisode.audioStreams.length > 0 ? (
                <Text style={[styles.caption, {color: secondary}]}>
                  {`音轨：${targetResumeEpisode.audioStreams.map(s => s.displayTitle).join(' / ')}`}
                </Text>
              ) : null}
              {targetResumeEpisode.subtitleStreams.length > 0 ? (
                <Text style={[styles.caption, {color: secondary}]}>
                  {`字幕：${targetResumeEpisode.subtitleStreams.map(s => `${s.displayTitle}${s.isExternal ? ' (外挂)' : ''}`).join(' / ')}`}
                </Text>
              ) : null}
            </View>
          ) : null}

          {errorMessage ? (
            <Text accessibilityRole="alert" style={[styles.error, dark ? styles.errorDark : styles.errorLight]}>
              {errorMessage}
            </Text>
          ) : null}

          {activeItem.itemType === 'Series' ? (
            <View style={styles.episodesSection}>
              <Text style={[styles.sectionTitle, {color: foreground}]}>剧集</Text>
              {loadingEpisodes ? (
                <ActivityIndicator accessibilityLabel="正在读取剧集列表" color={accent} />
              ) : episodes.length === 0 ? (
                <Text style={[styles.caption, {color: secondary}]}>暂无可播放剧集。</Text>
              ) : (
                episodes.map(ep => {
                  const pct =
                    ep.durationMs > 0 && ep.positionMs > 0
                      ? Math.min(100, Math.round((ep.positionMs / ep.durationMs) * 100))
                      : 0;
                  return (
                    <Pressable
                      key={ep.compositeId}
                      accessibilityRole="button"
                      accessibilityLabel={`播放第 ${ep.episodeNumber ?? ''} 集 ${ep.name}`}
                      disabled={startingPlayback}
                      onPress={() => {
                        startPlay(ep).catch(() => undefined);
                      }}
                      style={[styles.episodeRow, dark ? styles.cardDark : styles.cardLight]}
                    >
                      <View style={styles.episodeInfo}>
                        <Text numberOfLines={1} style={[styles.episodeTitle, {color: foreground}]}>
                          {`${ep.seasonNumber !== undefined ? `S${ep.seasonNumber} ` : ''}${ep.episodeNumber !== undefined ? `E${ep.episodeNumber} · ` : ''}${ep.name}`}
                        </Text>
                        <Text style={[styles.caption, {color: secondary}]}>
                          {[
                            ep.durationMs > 0 ? formatTime(ep.durationMs) : null,
                            ep.played ? '已看完' : pct > 0 ? `已看 ${pct}%` : '未看',
                          ]
                            .filter(Boolean)
                            .join(' · ')}
                        </Text>
                      </View>
                      <Text style={[styles.episodePlay, {color: accent}]}>直链起播 ›</Text>
                    </Pressable>
                  );
                })
              )}
            </View>
          ) : null}
        </ScrollView>
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  root: {flex: 1},
  rootDark: {backgroundColor: orvexDarkPalette.canvas},
  rootLight: {backgroundColor: orvexLightPalette.canvas},
  header: {
    minHeight: 52,
    paddingHorizontal: 20,
    paddingBottom: 8,
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
  },
  headerBadge: {...orvexType.footnote, fontWeight: '600'},
  doneBtn: {minWidth: 56, minHeight: 40, alignItems: 'flex-end', justifyContent: 'center'},
  doneText: {...orvexType.callout, fontWeight: '600'},
  content: {paddingHorizontal: 20, paddingBottom: 28, gap: 14},
  heroImage: {
    width: '100%',
    aspectRatio: 16 / 9,
    borderRadius: orvexRadius.l,
    resizeMode: 'cover',
  },
  titleBlock: {gap: 4},
  title: {...orvexType.title2, fontWeight: '800'},
  caption: {...orvexType.footnote},
  playButton: {
    minHeight: 48,
    borderRadius: orvexRadius.capsule,
    alignItems: 'center',
    justifyContent: 'center',
    paddingHorizontal: 20,
  },
  playDisabled: {opacity: 0.55},
  playText: {color: orvexDarkPalette.onMedia, ...orvexType.callout, fontWeight: '700'},
  overview: {...orvexType.subhead},
  card: {
    padding: 12,
    borderRadius: orvexRadius.m,
    borderWidth: StyleSheet.hairlineWidth,
    gap: 4,
  },
  cardDark: {
    borderColor: orvexDarkPalette.separator,
    backgroundColor: orvexDarkPalette.surface,
  },
  cardLight: {
    borderColor: orvexLightPalette.separator,
    backgroundColor: orvexLightPalette.surface,
  },
  sectionTitle: {...orvexType.callout, fontWeight: '700'},
  error: {...orvexType.footnote},
  errorDark: {color: orvexDarkPalette.danger},
  errorLight: {color: orvexLightPalette.danger},
  episodesSection: {gap: 8},
  episodeRow: {
    flexDirection: 'row',
    alignItems: 'center',
    padding: 12,
    borderRadius: orvexRadius.m,
    borderWidth: StyleSheet.hairlineWidth,
    gap: 10,
  },
  episodeInfo: {flex: 1, gap: 3},
  episodeTitle: {...orvexType.subhead, fontWeight: '600'},
  episodePlay: {...orvexType.footnote, fontWeight: '700'},
});
