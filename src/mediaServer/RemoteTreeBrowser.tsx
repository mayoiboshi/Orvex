import React, {useCallback, useEffect, useMemo, useRef, useState} from 'react';
import {
  ActivityIndicator,
  Alert,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  View,
} from 'react-native';
import {downloadBridge} from '../downloads/downloadBridge';
import {formatByteSize} from '../downloads/formatters';
import type {ImportedMedia} from '../media/libraryState';
import {getSecret} from '../settings/secureStore';
import {
  getOrvexTheme,
  orvexDarkPalette,
  orvexLightPalette,
  orvexRadius,
  orvexType,
} from '../ui/designTokens';
import {FilterChipV2} from '../ui/V2Chrome';
import {mediaServerTokenKey} from './mediaServerStore';
import {
  formatRemoteCompositeId,
  type MediaServerConfig,
  type MediaServerRuntimeState,
  type RemoteTreeEntry,
} from './mediaServerTypes';
import type {OpenListMediaClient} from './openListMediaClient';
import {
  isContinuingRemoteHistory,
  loadRemotePlaybackHistory,
} from './remotePlaybackHistoryStore';
import {remoteTreeEntryToImportedMedia} from './remotePlaybackSync';
import {normalizeRemoteTreePath, parentRemoteTreePath} from './remoteTreeMediaUtils';
import type {ThunderClient} from './thunderClient';
import {buildWebdavBasicAuthHeader, type WebdavClient} from './webdavClient';

type Props = {
  server: MediaServerConfig;
  runtimeState?: MediaServerRuntimeState;
  openListClient: OpenListMediaClient;
  webdavClient: WebdavClient;
  thunderClient?: ThunderClient;
  query: string;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  onPlayRemote: (
    media: ImportedMedia,
    positionMs: number,
    queue?: ImportedMedia[],
    queueIndex?: number,
  ) => void;
  onReauthorizeThunder?: () => Promise<void> | void;
  onOpenServerSettings: () => void;
};

type Crumb = {label: string; path: string};

function buildBreadcrumbs(currentPath: string): Crumb[] {
  const normalized = normalizeRemoteTreePath(currentPath);
  if (normalized === '/') return [{label: '根目录', path: '/'}];
  const segments = normalized.split('/').filter(Boolean);
  const crumbs: Crumb[] = [{label: '根目录', path: '/'}];
  let acc = '';
  for (const seg of segments) {
    acc += `/${seg}`;
    crumbs.push({label: seg, path: acc});
  }
  return crumbs;
}

export function RemoteTreeBrowser({
  server,
  runtimeState,
  openListClient,
  webdavClient,
  thunderClient,
  query,
  dark,
  foreground,
  secondary,
  accent,
  onPlayRemote,
  onReauthorizeThunder,
  onOpenServerSettings,
}: Props) {
  const theme = getOrvexTheme(dark);
  const initialPath = normalizeRemoteTreePath(server.rootPath);
  const [currentPath, setCurrentPath] = useState(initialPath);
  const [entries, setEntries] = useState<RemoteTreeEntry[]>([]);
  const [viewMode, setViewMode] = useState<'list' | 'grid'>('list');
  const [loading, setLoading] = useState(false);
  const [busyPath, setBusyPath] = useState<string | null>(null);
  const [errorMessage, setErrorMessage] = useState('');
  const abortRef = useRef<AbortController | null>(null);

  useEffect(() => {
    setCurrentPath(normalizeRemoteTreePath(server.rootPath));
    setEntries([]);
    setErrorMessage('');
  }, [server.id, server.rootPath]);

  const loadDirectory = useCallback(
    async (targetPath: string, refresh = false) => {
      abortRef.current?.abort();
      const controller = new AbortController();
      abortRef.current = controller;
      setLoading(true);
      setErrorMessage('');
      try {
        let list: RemoteTreeEntry[];
        if (server.kind === 'openlist') {
          list = await openListClient.listDirectory(server, targetPath, controller.signal, refresh);
        } else if (server.kind === 'thunder') {
          if (!thunderClient) throw new Error('迅雷云盘客户端未初始化。');
          list = await thunderClient.listDirectory(server, targetPath, controller.signal, refresh);
        } else {
          list = await webdavClient.listDirectory(server, targetPath, controller.signal);
        }
        if (controller.signal.aborted || abortRef.current !== controller) return;
        setEntries(list);
      } catch (err) {
        if (controller.signal.aborted || abortRef.current !== controller) return;
        setErrorMessage(err instanceof Error ? err.message : '读取远端目录失败。');
      } finally {
        if (abortRef.current === controller) {
          abortRef.current = null;
          setLoading(false);
        }
      }
    },
    [openListClient, server, thunderClient, webdavClient],
  );

  useEffect(() => {
    loadDirectory(currentPath).catch(() => undefined);
    return () => {
      abortRef.current?.abort();
    };
  }, [currentPath, loadDirectory]);

  const filteredEntries = useMemo(() => {
    const clean = query.trim().toLowerCase();
    if (!clean) return entries;
    return entries.filter(item => item.name.toLowerCase().includes(clean));
  }, [entries, query]);

  const breadcrumbs = useMemo(() => buildBreadcrumbs(currentPath), [currentPath]);
  const serverOffline = runtimeState?.status === 'unauthorized' || runtimeState?.status === 'offline';

  const handlePlayEntry = useCallback(
    async (entry: RemoteTreeEntry) => {
      if (busyPath) return;
      setBusyPath(entry.path);
      try {
        const videoSiblings = entries.filter(item => item.isVideo);
        const historyList = await loadRemotePlaybackHistory().catch(() => []);
        const targetCompositeId = formatRemoteCompositeId(server.kind, server.id, entry.path);
        const savedHist = historyList.find(h => h.compositeId === targetCompositeId);
        const resumeMs = savedHist && isContinuingRemoteHistory(savedHist) ? savedHist.positionMs : 0;

        if (server.kind === 'openlist') {
          const resolved = await openListClient.resolvePlayback(server, entry.path, entries);
          const currentMedia = remoteTreeEntryToImportedMedia(
            server,
            entry,
            resolved.streamUrl,
            resolved.subtitles,
          );
          const queue = videoSiblings.map(sibling =>
            sibling.path === entry.path
              ? currentMedia
              : remoteTreeEntryToImportedMedia(
                  server,
                  sibling,
                  openListClient.buildQueuedEntryUrl(server, sibling),
                  (sibling.subtitleEntries ?? []).map((sub, idx) => ({
                    url: openListClient.buildQueuedEntryUrl(server, {
                      ...sibling,
                      name: sub.name,
                      path: sub.path,
                      sign: sub.sign,
                    }),
                    title: sub.name,
                    isDefault: idx === 0,
                  })),
                ),
          );
          const queueIndex = Math.max(0, queue.findIndex(q => q.id === currentMedia.id));
          onPlayRemote(currentMedia, resumeMs, queue, queueIndex);
          return;
        }

        if (server.kind === 'thunder') {
          if (!thunderClient) throw new Error('迅雷云盘客户端未初始化。');
          const resolved = await thunderClient.resolvePlayback(server, entry, entries);
          const currentMedia = remoteTreeEntryToImportedMedia(
            server,
            entry,
            resolved.streamUrl,
            resolved.subtitles,
            {userAgent: resolved.userAgent},
          );
          onPlayRemote(currentMedia, resumeMs, [currentMedia], 0);
          return;
        }

        const buildWebdavMedia = (target: RemoteTreeEntry): ImportedMedia => {
          const subs = (target.subtitleEntries ?? [])
            .filter(sub => Boolean(sub.url))
            .map((sub, idx) => ({url: sub.url!, title: sub.name, isDefault: idx === 0}));
          return remoteTreeEntryToImportedMedia(
            server,
            target,
            webdavClient.buildWebdavFileUrl(server, target.path),
            subs,
          );
        };
        const currentMedia = buildWebdavMedia(entry);
        const queue = videoSiblings.map(buildWebdavMedia);
        const queueIndex = Math.max(0, queue.findIndex(q => q.id === currentMedia.id));
        onPlayRemote(currentMedia, resumeMs, queue, queueIndex);
      } catch (err) {
        const baseMsg = err instanceof Error ? err.message : '无法解析云端播放地址';
        const proxyTip =
          server.kind === 'openlist' && server.transportMode === 'direct'
            ? '\n提示：迅雷/115 等网盘直链校验 User-Agent，建议在「远程媒体与网盘」中切换为 OpenList 优先 /p 代理流模式。'
            : '';
        Alert.alert('无法起播', `${baseMsg}${proxyTip}`);
      } finally {
        setBusyPath(prev => (prev === entry.path ? null : prev));
      }
    },
    [busyPath, entries, onPlayRemote, openListClient, server, thunderClient, webdavClient],
  );

  const handleCacheToLocal = useCallback(
    async (entry: RemoteTreeEntry) => {
      if (busyPath) return;
      if (!downloadBridge.isSupported()) {
        Alert.alert('暂不支持', '当前环境未启用本机多线程下载引擎');
        return;
      }
      setBusyPath(entry.path);
      try {
        if (server.kind === 'openlist') {
          const resolved = await openListClient.resolvePlayback(server, entry.path, entries);
          await downloadBridge.addHttpDownload(resolved.streamUrl, {title: entry.name});
        } else if (server.kind === 'thunder') {
          if (!thunderClient) throw new Error('迅雷云盘客户端未初始化。');
          const resolved = await thunderClient.resolvePlayback(server, entry, entries);
          await downloadBridge.addHttpDownload(resolved.downloadUrl, {
            title: entry.name,
            headers: {'User-Agent': resolved.userAgent},
          });
        } else {
          const secret = server.accessToken ?? (await getSecret(mediaServerTokenKey(server.id))) ?? undefined;
          const authHeader = buildWebdavBasicAuthHeader(server.username, secret);
          await downloadBridge.addHttpDownload(webdavClient.buildWebdavFileUrl(server, entry.path), {
            title: entry.name,
            ...(authHeader ? {headers: {Authorization: authHeader}} : {}),
          });
        }
        Alert.alert('已加入本机下载', `「${entry.name}」已派发至受管下载目录，可在「探索 → 下载队列」查看进度。`);
      } catch (err) {
        Alert.alert('缓存失败', err instanceof Error ? err.message : '无法启动本机下载任务');
      } finally {
        setBusyPath(prev => (prev === entry.path ? null : prev));
      }
    },
    [busyPath, entries, openListClient, server, thunderClient, webdavClient],
  );

  return (
    <View testID="remote-tree-browser" style={localStyles.root}>
      <View style={localStyles.toolbarRow}>
        <ScrollView
          horizontal
          showsHorizontalScrollIndicator={false}
          contentContainerStyle={localStyles.crumbRow}
          style={localStyles.crumbScroll}
        >
          {breadcrumbs.map((crumb, index) => (
            <FilterChipV2
              key={crumb.path}
              testID={`tree-crumb-${index}`}
              label={index === 0 ? crumb.label : `/ ${crumb.label}`}
              selected={crumb.path === currentPath}
              dark={dark}
              onPress={() => setCurrentPath(crumb.path)}
            />
          ))}
        </ScrollView>
        {currentPath !== '/' ? (
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="返回上一级目录"
            onPress={() => setCurrentPath(parentRemoteTreePath(currentPath))}
            style={[localStyles.toolBtn, dark ? localStyles.borderDark : localStyles.borderLight]}
          >
            <Text style={[localStyles.toolBtnText, {color: foreground}]}>上一级</Text>
          </Pressable>
        ) : null}
        <Pressable
          accessibilityRole="button"
          accessibilityLabel={viewMode === 'list' ? '切换网格视图' : '切换列表视图'}
          onPress={() => setViewMode(prev => (prev === 'list' ? 'grid' : 'list'))}
          style={[localStyles.toolBtn, dark ? localStyles.borderDark : localStyles.borderLight]}
        >
          <Text style={[localStyles.toolBtnText, {color: accent}]}>
            {viewMode === 'list' ? '网格' : '列表'}
          </Text>
        </Pressable>
        <Pressable
          accessibilityRole="button"
          accessibilityLabel="刷新当前远端目录"
          onPress={() => {
            loadDirectory(currentPath, true).catch(() => undefined);
          }}
          style={[localStyles.toolBtn, dark ? localStyles.borderDark : localStyles.borderLight]}
        >
          <Text style={[localStyles.toolBtnText, {color: foreground}]}>刷新</Text>
        </Pressable>
      </View>

      {errorMessage || serverOffline ? (
        <View
          accessibilityRole="alert"
          style={[localStyles.issueCard, dark ? localStyles.cardDark : localStyles.cardLight]}
        >
          <Text style={[localStyles.issueText, {color: theme.danger}]}>
            {errorMessage || runtimeState?.error || '无法连接当前远端来源。'}
          </Text>
          <View style={localStyles.issueActions}>
            {server.kind === 'thunder' && onReauthorizeThunder ? (
              <Pressable
                accessibilityRole="button"
                accessibilityLabel="刷新迅雷授权"
                onPress={() => {
                  Promise.resolve(onReauthorizeThunder())
                    .then(() => loadDirectory(currentPath, true))
                    .catch(() => undefined);
                }}
                style={[localStyles.actionBtn, {backgroundColor: accent}]}
              >
                <Text style={localStyles.actionBtnText}>刷新迅雷授权</Text>
              </Pressable>
            ) : null}
            <Pressable
              accessibilityRole="button"
              accessibilityLabel={`重试加载 ${server.name}`}
              onPress={() => {
                loadDirectory(currentPath, true).catch(() => undefined);
              }}
              style={[localStyles.toolBtn, dark ? localStyles.borderDark : localStyles.borderLight]}
            >
              <Text style={[localStyles.toolBtnText, {color: accent}]}>重试</Text>
            </Pressable>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="打开来源配置"
              onPress={onOpenServerSettings}
              style={[localStyles.toolBtn, dark ? localStyles.borderDark : localStyles.borderLight]}
            >
              <Text style={[localStyles.toolBtnText, {color: foreground}]}>管理来源</Text>
            </Pressable>
          </View>
        </View>
      ) : null}

      {loading && entries.length === 0 ? (
        <View style={localStyles.centerState}>
          <ActivityIndicator accessibilityLabel={`正在加载 ${server.name} 目录`} color={accent} />
        </View>
      ) : filteredEntries.length === 0 && !errorMessage ? (
        <View style={localStyles.centerState}>
          <Text style={[localStyles.emptyText, {color: secondary}]}>
            {query.trim() ? `当前目录中没有匹配「${query.trim()}」的条目。` : '当前目录为空（按层懒加载，未触发全盘扫描）。'}
          </Text>
        </View>
      ) : viewMode === 'list' ? (
        <View testID="remote-tree-list" style={localStyles.listWrap}>
          {filteredEntries.map(entry => {
            const subCount = entry.subtitleEntries?.length ?? 0;
            const rowBusy = busyPath === entry.path;
            return (
              <View
                key={entry.path}
                style={[localStyles.rowCard, dark ? localStyles.cardDark : localStyles.cardLight]}
              >
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel={entry.isDir ? `进入目录 ${entry.name}` : `播放 ${entry.name}`}
                  onPress={() => {
                    if (entry.isDir) setCurrentPath(entry.path);
                    else if (entry.isVideo) handlePlayEntry(entry).catch(() => undefined);
                  }}
                  style={localStyles.rowMain}
                >
                  <Text style={localStyles.entryGlyph}>{entry.isDir ? '📁' : entry.isVideo ? '🎬' : '📄'}</Text>
                  <View style={localStyles.rowCopy}>
                    <Text numberOfLines={1} style={[localStyles.entryTitle, {color: foreground}]}>
                      {entry.name}
                    </Text>
                    <View style={localStyles.metaRow}>
                      <Text style={[localStyles.metaText, {color: secondary}]}>
                        {entry.isDir ? '文件夹' : formatByteSize(entry.size)}
                      </Text>
                      {subCount > 0 ? (
                        <View style={localStyles.subBadge}>
                          <Text style={localStyles.subBadgeText}>{`外挂字幕 ×${subCount}`}</Text>
                        </View>
                      ) : null}
                    </View>
                  </View>
                </Pressable>
                {entry.isVideo ? (
                  <View style={localStyles.rowActions}>
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel={`直接播放 ${entry.name}`}
                      disabled={rowBusy}
                      onPress={() => {
                        handlePlayEntry(entry).catch(() => undefined);
                      }}
                      style={[localStyles.actionBtn, {backgroundColor: accent}]}
                    >
                      <Text style={localStyles.actionBtnText}>{rowBusy ? '…' : '播放'}</Text>
                    </Pressable>
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel={`缓存到本地 ${entry.name}`}
                      disabled={rowBusy}
                      onPress={() => {
                        handleCacheToLocal(entry).catch(() => undefined);
                      }}
                      style={[localStyles.toolBtn, dark ? localStyles.borderDark : localStyles.borderLight]}
                    >
                      <Text style={[localStyles.toolBtnText, {color: foreground}]}>缓存</Text>
                    </Pressable>
                  </View>
                ) : null}
              </View>
            );
          })}
        </View>
      ) : (
        <View testID="remote-tree-grid" style={localStyles.gridWrap}>
          {filteredEntries.map(entry => {
            const subCount = entry.subtitleEntries?.length ?? 0;
            const rowBusy = busyPath === entry.path;
            return (
              <View
                key={entry.path}
                style={[localStyles.gridCard, dark ? localStyles.cardDark : localStyles.cardLight]}
              >
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel={entry.isDir ? `进入目录 ${entry.name}` : `播放 ${entry.name}`}
                  onPress={() => {
                    if (entry.isDir) setCurrentPath(entry.path);
                    else if (entry.isVideo) handlePlayEntry(entry).catch(() => undefined);
                  }}
                  style={localStyles.gridThumb}
                >
                  <Text style={localStyles.gridGlyph}>{entry.isDir ? '📁' : entry.isVideo ? '🎬' : '📄'}</Text>
                  {subCount > 0 ? (
                    <View style={localStyles.gridSubTag}>
                      <Text style={localStyles.gridSubText}>{`字幕 ×${subCount}`}</Text>
                    </View>
                  ) : null}
                </Pressable>
                <Text numberOfLines={2} style={[localStyles.entryTitle, {color: foreground}]}>
                  {entry.name}
                </Text>
                {entry.isVideo ? (
                  <View style={localStyles.rowActions}>
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel={`直接播放 ${entry.name}`}
                      disabled={rowBusy}
                      onPress={() => {
                        handlePlayEntry(entry).catch(() => undefined);
                      }}
                      style={[localStyles.actionBtn, localStyles.flexBtn, {backgroundColor: accent}]}
                    >
                      <Text style={localStyles.actionBtnText}>播放</Text>
                    </Pressable>
                    <Pressable
                      accessibilityRole="button"
                      accessibilityLabel={`缓存到本地 ${entry.name}`}
                      disabled={rowBusy}
                      onPress={() => {
                        handleCacheToLocal(entry).catch(() => undefined);
                      }}
                      style={[localStyles.toolBtn, localStyles.flexBtn, dark ? localStyles.borderDark : localStyles.borderLight]}
                    >
                      <Text style={[localStyles.toolBtnText, {color: foreground}]}>缓存</Text>
                    </Pressable>
                  </View>
                ) : null}
              </View>
            );
          })}
        </View>
      )}
    </View>
  );
}

const localStyles = StyleSheet.create({
  root: {gap: 12},
  toolbarRow: {flexDirection: 'row', alignItems: 'center', gap: 6},
  crumbScroll: {flex: 1},
  crumbRow: {gap: 6, paddingVertical: 2},
  toolBtn: {
    minHeight: 34,
    paddingHorizontal: 10,
    borderRadius: orvexRadius.s,
    borderWidth: StyleSheet.hairlineWidth,
    alignItems: 'center',
    justifyContent: 'center',
  },
  toolBtnText: {...orvexType.footnote, fontWeight: '600'},
  borderDark: {borderColor: orvexDarkPalette.separator},
  borderLight: {borderColor: orvexLightPalette.separator},
  cardDark: {borderColor: orvexDarkPalette.separator, backgroundColor: orvexDarkPalette.surface},
  cardLight: {borderColor: orvexLightPalette.separator, backgroundColor: orvexLightPalette.surface},
  issueCard: {
    padding: 12,
    borderRadius: orvexRadius.m,
    borderWidth: StyleSheet.hairlineWidth,
    gap: 8,
  },
  issueText: {...orvexType.footnote},
  issueActions: {flexDirection: 'row', gap: 8},
  centerState: {paddingVertical: 32, alignItems: 'center', justifyContent: 'center'},
  emptyText: {...orvexType.subhead, textAlign: 'center'},
  listWrap: {gap: 8},
  rowCard: {
    flexDirection: 'row',
    alignItems: 'center',
    justifyContent: 'space-between',
    gap: 10,
    padding: 11,
    borderRadius: orvexRadius.m,
    borderWidth: StyleSheet.hairlineWidth,
  },
  rowMain: {flex: 1, flexDirection: 'row', alignItems: 'center', gap: 10},
  entryGlyph: {...orvexType.title2},
  rowCopy: {flex: 1, gap: 3},
  entryTitle: {...orvexType.subhead, fontWeight: '600'},
  metaRow: {flexDirection: 'row', alignItems: 'center', gap: 8},
  metaText: {...orvexType.caption},
  subBadge: {
    borderRadius: orvexRadius.xs,
    backgroundColor: 'rgba(34, 197, 94, 0.16)',
    paddingHorizontal: 6,
    paddingVertical: 2,
  },
  subBadgeText: {color: '#22C55E', ...orvexType.caption2, fontWeight: '700'},
  rowActions: {flexDirection: 'row', gap: 6},
  actionBtn: {
    minHeight: 34,
    paddingHorizontal: 12,
    borderRadius: orvexRadius.s,
    alignItems: 'center',
    justifyContent: 'center',
  },
  actionBtnText: {color: orvexDarkPalette.onMedia, ...orvexType.footnote, fontWeight: '700'},
  gridWrap: {flexDirection: 'row', flexWrap: 'wrap', gap: 10},
  gridCard: {
    width: '48%',
    padding: 10,
    borderRadius: orvexRadius.m,
    borderWidth: StyleSheet.hairlineWidth,
    gap: 8,
  },
  gridThumb: {
    height: 76,
    borderRadius: orvexRadius.s,
    backgroundColor: 'rgba(128,128,128,0.14)',
    alignItems: 'center',
    justifyContent: 'center',
    position: 'relative',
  },
  gridGlyph: {...orvexType.largeTitle},
  gridSubTag: {
    position: 'absolute',
    top: 6,
    right: 6,
    borderRadius: orvexRadius.xs,
    backgroundColor: orvexDarkPalette.mediaScrim,
    paddingHorizontal: 6,
    paddingVertical: 2,
  },
  gridSubText: {color: orvexDarkPalette.onMedia, ...orvexType.caption2, fontWeight: '700'},
  flexBtn: {flex: 1},
});
