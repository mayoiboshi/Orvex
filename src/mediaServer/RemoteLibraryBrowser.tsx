import React, {useCallback, useEffect, useRef, useState} from 'react';
import {
  ActivityIndicator,
  Image,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import {getOrvexTheme, orvexDarkPalette, orvexLightPalette, orvexRadius, orvexType} from '../ui/designTokens';
import {libraryPosterGridMetrics} from '../ui/libraryGeometry';
import {FilterChipV2} from '../ui/V2Chrome';
import type {EmbyJellyfinClient} from './embyJellyfinClient';
import type {
  MediaServerConfig,
  MediaServerRuntimeState,
  RemoteLibraryView,
  RemoteMediaItem,
} from './mediaServerTypes';

const PAGE_LIMIT = 40;

type Props = {
  server: MediaServerConfig;
  views: RemoteLibraryView[];
  runtimeState?: MediaServerRuntimeState;
  client: EmbyJellyfinClient;
  query: string;
  width: number;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  onSelectItem: (item: RemoteMediaItem) => void;
  onOpenServerSettings: () => void;
};

export function RemoteLibraryBrowser({
  server,
  views,
  runtimeState,
  client,
  query,
  width,
  dark,
  foreground,
  secondary,
  accent,
  onSelectItem,
  onOpenServerSettings,
}: Props) {
  const theme = getOrvexTheme(dark);
  const [selectedViewId, setSelectedViewId] = useState<string | null>(null);
  const [items, setItems] = useState<RemoteMediaItem[]>([]);
  const [totalCount, setTotalCount] = useState(0);
  const [loading, setLoading] = useState(false);
  const [loadingMore, setLoadingMore] = useState(false);
  const [errorMessage, setErrorMessage] = useState('');
  const [posterFailures, setPosterFailures] = useState<Record<string, boolean>>({});
  const abortRef = useRef<AbortController | null>(null);
  const prevQueryRef = useRef(query);

  useEffect(() => {
    setSelectedViewId(null);
    setItems([]);
    setTotalCount(0);
    setErrorMessage('');
  }, [server.id]);

  const fetchPage = useCallback(
    async (startIndex: number, append: boolean, viewId: string | null, searchTerm: string) => {
      abortRef.current?.abort();
      const controller = new AbortController();
      abortRef.current = controller;
      if (append) setLoadingMore(true);
      else setLoading(true);
      setErrorMessage('');

      try {
        const res = await client.getLibraryItems(
          server,
          {
            parentId: viewId ?? undefined,
            searchTerm: searchTerm.trim() || undefined,
            startIndex,
            limit: PAGE_LIMIT,
          },
          controller.signal,
        );
        if (controller.signal.aborted || abortRef.current !== controller) return;
        setTotalCount(res.totalRecordCount);
        setItems(prev => {
          if (!append) return res.items;
          const seen = new Set(prev.map(existing => existing.compositeId));
          return [...prev, ...res.items.filter(next => !seen.has(next.compositeId))];
        });
      } catch (error) {
        if (controller.signal.aborted || abortRef.current !== controller) return;
        setErrorMessage(error instanceof Error ? error.message : '加载远端媒体库失败。');
      } finally {
        if (abortRef.current === controller) {
          abortRef.current = null;
          setLoading(false);
          setLoadingMore(false);
        }
      }
    },
    [client, server],
  );

  useEffect(() => {
    const queryChanged = prevQueryRef.current !== query;
    prevQueryRef.current = query;
    const delayMs = queryChanged && query.trim().length > 0 ? 250 : 0;
    if (delayMs === 0) {
      fetchPage(0, false, selectedViewId, query).catch(() => undefined);
      return () => {
        abortRef.current?.abort();
      };
    }
    const timer = setTimeout(() => {
      fetchPage(0, false, selectedViewId, query).catch(() => undefined);
    }, delayMs);
    return () => {
      clearTimeout(timer);
      abortRef.current?.abort();
    };
  }, [fetchPage, selectedViewId, query]);

  const {itemWidth, gap} = libraryPosterGridMetrics(width);
  const posterHeight = Math.round(itemWidth * 1.48);
  const hasMore = items.length < totalCount;
  const serverOffline = runtimeState?.status === 'unauthorized' || runtimeState?.status === 'offline';

  return (
    <View testID="remote-library-browser" style={localStyles.root}>
      <ScrollView
        horizontal
        showsHorizontalScrollIndicator={false}
        contentContainerStyle={localStyles.viewsRow}
      >
        <FilterChipV2
          label="全部媒体"
          selected={selectedViewId === null}
          dark={dark}
          onPress={() => setSelectedViewId(null)}
        />
        {views.map(view => (
          <FilterChipV2
            key={view.id}
            label={view.name}
            selected={selectedViewId === view.id}
            dark={dark}
            onPress={() => setSelectedViewId(view.id)}
          />
        ))}
      </ScrollView>

      {errorMessage || serverOffline ? (
        <View
          accessibilityRole="alert"
          style={[
            localStyles.issueCard,
            dark ? localStyles.cardDark : localStyles.cardLight,
          ]}
        >
          <Text style={[localStyles.issueText, {color: theme.danger}]}>
            {errorMessage || runtimeState?.error || '无法连接当前媒体服务器。'}
          </Text>
          <View style={localStyles.issueActions}>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel={`重试加载 ${server.name}`}
              onPress={() => {
                fetchPage(0, false, selectedViewId, query).catch(() => undefined);
              }}
              style={[localStyles.smallAction, dark ? localStyles.borderDark : localStyles.borderLight]}
            >
              <Text style={[localStyles.smallActionText, {color: accent}]}>重试</Text>
            </Pressable>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="打开服务器管理"
              onPress={onOpenServerSettings}
              style={[localStyles.smallAction, dark ? localStyles.borderDark : localStyles.borderLight]}
            >
              <Text style={[localStyles.smallActionText, {color: foreground}]}>管理服务器</Text>
            </Pressable>
          </View>
        </View>
      ) : null}

      {loading && items.length === 0 ? (
        <View style={localStyles.centerState}>
          <ActivityIndicator accessibilityLabel={`正在加载 ${server.name}`} color={accent} />
        </View>
      ) : items.length === 0 && !errorMessage ? (
        <View style={localStyles.centerState}>
          <Text style={[localStyles.emptyText, {color: secondary}]}>
            {query.trim() ? `在「${server.name}」中没有找到匹配「${query.trim()}」的作品。` : `「${server.name}」当前分类暂无内容。`}
          </Text>
        </View>
      ) : (
        <View testID="remote-library-grid" style={[localStyles.grid, {gap}]}>
          {items.map(item => {
            const pct =
              item.durationMs > 0 && item.positionMs > 0
                ? Math.max(0, Math.min(100, Math.round((item.positionMs / item.durationMs) * 100)))
                : 0;
            const showImage = Boolean(item.posterUrl) && !posterFailures[item.compositeId];
            return (
              <Pressable
                key={item.compositeId}
                accessibilityRole="button"
                accessibilityLabel={`打开远端作品 ${item.name}`}
                onPress={() => onSelectItem(item)}
                style={[localStyles.card, {width: itemWidth}]}
              >
                <View
                  style={[
                    localStyles.posterWrap,
                    {
                      width: itemWidth,
                      height: posterHeight,
                      backgroundColor: dark ? orvexDarkPalette.artworkPlaceholder : orvexLightPalette.artworkPlaceholder,
                    },
                  ]}
                >
                  {showImage ? (
                    <Image
                      source={{uri: item.posterUrl}}
                      onError={() => setPosterFailures(prev => ({...prev, [item.compositeId]: true}))}
                      style={localStyles.posterImg}
                    />
                  ) : (
                    <Text numberOfLines={2} style={[localStyles.fallbackTitle, {color: secondary}]}>
                      {item.name}
                    </Text>
                  )}
                  {item.communityRating ? (
                    <View style={localStyles.ratingPill}>
                      <Text style={localStyles.ratingText}>★ {item.communityRating.toFixed(1)}</Text>
                    </View>
                  ) : null}
                  {pct > 0 ? (
                    <View style={localStyles.progressTrack}>
                      <View style={[localStyles.progressFill, {width: `${pct}%`, backgroundColor: accent}]} />
                    </View>
                  ) : null}
                </View>
                <Text numberOfLines={1} style={[localStyles.itemTitle, {color: foreground}]}>
                  {item.name}
                </Text>
                <Text numberOfLines={1} style={[localStyles.itemSub, {color: secondary}]}>
                  {item.productionYear ? String(item.productionYear) : item.itemType === 'Series' ? '剧集' : '影片'}
                </Text>
              </Pressable>
            );
          })}
        </View>
      )}

      {hasMore ? (
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={`加载更多 ${server.name} 媒体`}
          disabled={loadingMore}
          onPress={() => {
            fetchPage(items.length, true, selectedViewId, query).catch(() => undefined);
          }}
          style={[localStyles.loadMoreBtn, dark ? localStyles.borderDark : localStyles.borderLight]}
        >
          {loadingMore ? (
            <ActivityIndicator color={accent} />
          ) : (
            <Text style={[localStyles.loadMoreText, {color: accent}]}>
              {`加载更多（${items.length} / ${totalCount}）`}
            </Text>
          )}
        </Pressable>
      ) : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  root: {gap: 12},
  viewsRow: {gap: 8, paddingVertical: 2},
  issueCard: {
    padding: 12,
    borderRadius: orvexRadius.m,
    borderWidth: StyleSheet.hairlineWidth,
    gap: 8,
  },
  cardDark: {borderColor: orvexDarkPalette.separator, backgroundColor: orvexDarkPalette.surface},
  cardLight: {borderColor: orvexLightPalette.separator, backgroundColor: orvexLightPalette.surface},
  issueText: {...orvexType.footnote},
  issueActions: {flexDirection: 'row', gap: 8},
  smallAction: {
    minHeight: 34,
    paddingHorizontal: 12,
    borderRadius: orvexRadius.s,
    borderWidth: StyleSheet.hairlineWidth,
    alignItems: 'center',
    justifyContent: 'center',
  },
  smallActionText: {...orvexType.footnote, fontWeight: '600'},
  borderDark: {borderColor: orvexDarkPalette.separator},
  borderLight: {borderColor: orvexLightPalette.separator},
  centerState: {paddingVertical: 32, alignItems: 'center', justifyContent: 'center'},
  emptyText: {...orvexType.subhead, textAlign: 'center'},
  grid: {flexDirection: 'row', flexWrap: 'wrap'},
  card: {gap: 4},
  posterWrap: {
    borderRadius: orvexRadius.s,
    overflow: 'hidden',
    alignItems: 'center',
    justifyContent: 'center',
    position: 'relative',
  },
  posterImg: {width: '100%', height: '100%', resizeMode: 'cover'},
  fallbackTitle: {...orvexType.caption, fontWeight: '600', textAlign: 'center', paddingHorizontal: 8},
  ratingPill: {
    position: 'absolute',
    top: 6,
    right: 6,
    borderRadius: orvexRadius.xs,
    backgroundColor: orvexDarkPalette.mediaScrim,
    paddingHorizontal: 5,
    paddingVertical: 2,
  },
  ratingText: {color: orvexDarkPalette.onMedia, ...orvexType.caption2, fontWeight: '700'},
  progressTrack: {
    position: 'absolute',
    left: 0,
    right: 0,
    bottom: 0,
    height: 3,
    backgroundColor: 'rgba(255,255,255,0.28)',
  },
  progressFill: {height: '100%'},
  itemTitle: {...orvexType.footnote, fontWeight: '600'},
  itemSub: {...orvexType.caption2},
  loadMoreBtn: {
    minHeight: 42,
    borderRadius: orvexRadius.s,
    borderWidth: StyleSheet.hairlineWidth,
    alignItems: 'center',
    justifyContent: 'center',
    marginTop: 4,
  },
  loadMoreText: {...orvexType.subhead, fontWeight: '600'},
});
