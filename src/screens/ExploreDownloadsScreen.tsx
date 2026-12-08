import React, {memo, useCallback, useEffect, useMemo, useRef, useState} from 'react';
import {
  ActivityIndicator,
  Alert,
  Pressable,
  ScrollView,
  StyleSheet,
  Switch,
  Text,
  TextInput,
  View,
} from 'react-native';

import {DownloadFilePickerModal} from '../downloads/DownloadFilePickerModal';
import {ManualImportModal} from '../downloads/ManualImportModal';
import {RemoteBackendsModal} from '../downloads/RemoteBackendsModal';
import {SearchSourcesModal} from '../downloads/SearchSourcesModal';
import type {DownloadTaskSnapshot, SearchResultItem, SearchSortMode} from '../downloads/downloadTypes';
import {downloadStateLabel, formatByteSize, formatTransferRate} from '../downloads/formatters';
import {useDownloadController} from '../downloads/useDownloadController';
import {OrvexSymbol} from '../native/OrvexSymbol';
import {getOrvexTheme, orvexLightPalette, orvexRadius, orvexSpace, orvexType} from '../ui/designTokens';
import {styles} from '../ui/styles';
import {FilterChipV2, PageHeaderV2, SegmentedControlV2, TopActionCapsule} from '../ui/V2Chrome';

type DownloadController = ReturnType<typeof useDownloadController>;

const SEARCH_PAGE_SIZE = 30;

const SORT_OPTIONS: Array<{value: SearchSortMode; label: string}> = [
  {value: 'seeders', label: '做种最多'},
  {value: 'newest', label: '最新发布'},
  {value: 'size', label: '体积最大'},
  {value: 'default', label: '默认顺序'},
];

const DOWNLOAD_LIMIT_OPTIONS: Array<{kbps: number; label: string}> = [
  {kbps: 0, label: '不限'},
  {kbps: 2048, label: '2 MB/s'},
  {kbps: 5120, label: '5 MB/s'},
];

const UPLOAD_LIMIT_OPTIONS: Array<{kbps: number; label: string}> = [
  {kbps: 0, label: '不限'},
  {kbps: 512, label: '512 KB/s'},
  {kbps: 1024, label: '1 MB/s'},
];

const HTTP_SEGMENT_OPTIONS: Array<{segments: number; label: string}> = [
  {segments: 4, label: '4 线程'},
  {segments: 8, label: '8 线程'},
  {segments: 16, label: '16 线程'},
];

const SearchResultCard = memo(function SearchResultCardInner({
  item,
  dark,
  wide,
  foreground,
  secondary,
  accent,
  starting,
  onStartDownload,
}: {
  item: SearchResultItem;
  dark: boolean;
  wide: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  starting: boolean;
  onStartDownload: (item: SearchResultItem) => void;
}) {
  const theme = getOrvexTheme(dark);
  return (
    <View
      testID={`search-result-${item.id}`}
      style={[
        localStyles.card,
        wide && localStyles.wideCard,
        {backgroundColor: theme.surface},
        !dark && localStyles.lightShadow,
      ]}
    >
      <View style={localStyles.cardTopRow}>
        <Text numberOfLines={2} style={[localStyles.cardTitle, {color: foreground}]}>
          {item.title}
        </Text>
        <Pressable
          testID={`download-result-${item.id}`}
          accessibilityRole="button"
          accessibilityLabel={`下载 ${item.title}`}
          accessibilityState={{disabled: starting}}
          disabled={starting}
          onPress={() => onStartDownload(item)}
          style={[localStyles.downloadBtn, {backgroundColor: starting ? theme.fill : accent}]}
        >
          <Text style={[localStyles.downloadBtnText, {color: starting ? secondary : theme.onAccent}]}>
            {starting ? '获取中…' : '下载'}
          </Text>
        </Pressable>
      </View>

      <View style={localStyles.badgeRow}>
        <View style={[localStyles.badge, {backgroundColor: theme.accentSoft}]}>
          <Text style={[localStyles.badgeText, {color: accent}]}>{item.sourceName}</Text>
        </View>
        {item.fansub ? (
          <View style={[localStyles.badge, {backgroundColor: theme.fill}]}>
            <Text style={[localStyles.badgeText, {color: foreground}]}>{item.fansub}</Text>
          </View>
        ) : null}
        {item.resolution ? (
          <View style={[localStyles.badge, {backgroundColor: theme.fill}]}>
            <Text style={[localStyles.badgeText, {color: foreground}]}>{item.resolution}</Text>
          </View>
        ) : null}
        <View style={[localStyles.badge, {backgroundColor: theme.fill}]}>
          <Text style={[localStyles.badgeText, {color: secondary}]}>{item.downloadKind.toUpperCase()}</Text>
        </View>
      </View>

      <Text style={[localStyles.metaLine, {color: secondary}]}>
        {formatByteSize(item.sizeBytes)}
        {item.seeders !== undefined || item.leechers !== undefined
          ? ` · 做种 ${item.seeders ?? 0} · 下载 ${item.leechers ?? 0}`
          : ''}
      </Text>
    </View>
  );
});

const DownloadTaskCard = memo(function DownloadTaskCardInner({
  task,
  dark,
  foreground,
  secondary,
  accent,
  relinkValue,
  onRelinkDraftChange,
  onRelinkSubmit,
  onAutoRelink,
  onTogglePause,
  onOpenFiles,
  onToggleSequential,
  onPlayTask,
  onRequestRemove,
}: {
  task: DownloadTaskSnapshot;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  relinkValue: string;
  onRelinkDraftChange: (taskId: string, val: string) => void;
  onRelinkSubmit: (taskId: string, val: string) => void;
  onAutoRelink: (taskId: string) => void;
  onTogglePause: (taskId: string, isRunning: boolean) => void;
  onOpenFiles: (taskId: string) => void;
  onToggleSequential: (taskId: string, nextSequential: boolean) => void;
  onPlayTask: (task: DownloadTaskSnapshot) => void;
  onRequestRemove: (task: DownloadTaskSnapshot) => void;
}) {
  const theme = getOrvexTheme(dark);
  const isRunning = task.state === 'downloading' || task.state === 'metadata' || task.state === 'queued';
  const isCompleted = task.state === 'completed';
  const isLocalTorrent = task.engineKind === 'local-libtorrent';
  const isRemote = task.engineKind === 'remote-rpc';
  const hasPlayableVideo = !isRemote && (isCompleted || (isLocalTorrent && task.files.some(f => f.isVideo && f.progress >= 0.999)));
  const clampedProgress = Math.max(0, Math.min(1, task.progress));
  const engineLabel = task.remoteBackendName
    ? `远端 · ${task.remoteBackendName}`
    : task.engineKind === 'local-hls'
      ? 'HLS'
      : task.engineKind === 'local-http'
        ? ((task.activeSegments ?? 0) > 1 ? `HTTP ×${task.activeSegments}` : 'HTTP')
        : 'BT';

  return (
    <View
      testID={`download-task-${task.taskId}`}
      style={[localStyles.card, {backgroundColor: theme.surface}, !dark && localStyles.lightShadow]}
    >
      <View style={localStyles.cardTopRow}>
        <Text numberOfLines={2} style={[localStyles.cardTitle, {color: foreground}]}>
          {task.title}
        </Text>
        <View style={localStyles.badgeRow}>
          <View style={[localStyles.badge, {backgroundColor: theme.fill}]}>
            <Text style={[localStyles.badgeText, {color: secondary}]}>{engineLabel}</Text>
          </View>
          <View
            style={[
              localStyles.badge,
              {
                backgroundColor:
                  task.state === 'error' || task.state === 'expired'
                    ? theme.dangerSoft
                    : isCompleted
                      ? theme.accentSoft
                      : theme.fill,
              },
            ]}
          >
            <Text
              style={[
                localStyles.badgeText,
                {
                  color:
                    task.state === 'error' || task.state === 'expired'
                      ? theme.danger
                      : isCompleted
                        ? accent
                        : foreground,
                },
              ]}
            >
              {downloadStateLabel(task.state)}
            </Text>
          </View>
        </View>
      </View>

      <View style={[localStyles.progressTrack, {backgroundColor: theme.fill}]}>
        <View
          style={[
            localStyles.progressFill,
            {width: `${Math.round(clampedProgress * 100)}%`, backgroundColor: accent},
          ]}
        />
      </View>

      <Text style={[localStyles.metaLine, {color: secondary}]}>
        {Math.round(clampedProgress * 100)}% · {formatByteSize(task.downloadedBytes)} / {formatByteSize(task.totalBytes)}
        {isRunning ? ` · ↓ ${formatTransferRate(task.downloadRateBps)} · ↑ ${formatTransferRate(task.uploadRateBps)}` : ''}
        {isLocalTorrent && isRunning ? ` · 节点 ${task.numPeers} (做种 ${task.numSeeds})` : ''}
        {task.kind === 'hls' && (task.totalSegments ?? 0) > 0 ? ` · 切片 ${task.completedSegments ?? 0}/${task.totalSegments}` : ''}
        {task.kind === 'http' && isRunning && (task.activeSegments ?? 0) > 1 ? ` · ${task.activeSegments} 并发分片` : ''}
      </Text>

      {task.errorMessage ? (
        <Text style={[localStyles.errorLine, {color: theme.danger}]}>{task.errorMessage}</Text>
      ) : null}

      {task.state === 'expired' ? (
        <View style={[localStyles.relinkBox, {borderColor: theme.separator, backgroundColor: theme.fill}]}>
          <Text style={[localStyles.metaLine, {color: foreground}]}>
            {task.extractorHint
              ? '直链已失效（HTTP 403/410），可自动重提直链或手动填入等效链接续传：'
              : '直链已失效（HTTP 403/410），可输入等效新链接从断点处继续：'}
          </Text>
          {task.extractorHint ? (
            <Pressable
              testID={`auto-relink-${task.taskId}`}
              accessibilityRole="button"
              accessibilityLabel={`自动刷新直链续传 ${task.title}`}
              onPress={() => onAutoRelink(task.taskId)}
              style={[localStyles.actionBtn, {backgroundColor: accent}]}
            >
              <Text style={[localStyles.actionBtnText, {color: theme.onAccent}]}>自动刷新直链续传</Text>
            </Pressable>
          ) : null}
          <View style={localStyles.relinkRow}>
            <TextInput
              testID={`relink-input-${task.taskId}`}
              value={relinkValue}
              onChangeText={val => onRelinkDraftChange(task.taskId, val)}
              placeholder="粘贴同一文件的新 HTTP(S) 链接"
              placeholderTextColor={secondary}
              autoCapitalize="none"
              autoCorrect={false}
              style={[localStyles.relinkInput, {color: foreground, borderColor: theme.separator, backgroundColor: theme.surface}]}
            />
            <Pressable
              testID={`relink-submit-${task.taskId}`}
              accessibilityRole="button"
              accessibilityLabel={`更新链接续传 ${task.title}`}
              onPress={() => onRelinkSubmit(task.taskId, relinkValue)}
              style={[localStyles.actionBtn, {backgroundColor: accent}]}
            >
              <Text style={[localStyles.actionBtnText, {color: theme.onAccent}]}>更新链接续传</Text>
            </Pressable>
          </View>
        </View>
      ) : null}

      <View style={localStyles.taskActions}>
        {!isCompleted && task.state !== 'expired' ? (
          <Pressable
            testID={`toggle-task-${task.taskId}`}
            accessibilityRole="button"
            accessibilityLabel={isRunning ? `暂停 ${task.title}` : `继续 ${task.title}`}
            onPress={() => onTogglePause(task.taskId, isRunning)}
            style={[localStyles.actionBtn, {backgroundColor: theme.fill}]}
          >
            <Text style={[localStyles.actionBtnText, {color: foreground}]}>
              {isRunning ? '暂停' : '继续'}
            </Text>
          </Pressable>
        ) : null}

        {isLocalTorrent ? (
          <>
            <Pressable
              testID={`files-task-${task.taskId}`}
              accessibilityRole="button"
              accessibilityLabel={isCompleted ? `追加选集 ${task.title}` : `选择下载文件 ${task.title}`}
              onPress={() => onOpenFiles(task.taskId)}
              style={[localStyles.actionBtn, {backgroundColor: theme.fill}]}
            >
              <Text style={[localStyles.actionBtnText, {color: foreground}]}>
                {isCompleted ? '追加选集' : '选文件'}
              </Text>
            </Pressable>

            <Pressable
              testID={`sequential-task-${task.taskId}`}
              accessibilityRole="button"
              accessibilityLabel={`顺序下载 ${task.title}`}
              accessibilityState={{selected: task.sequential}}
              onPress={() => onToggleSequential(task.taskId, !task.sequential)}
              style={[
                localStyles.actionBtn,
                {backgroundColor: task.sequential ? theme.accentSoft : theme.fill},
              ]}
            >
              <Text style={[localStyles.actionBtnText, {color: task.sequential ? accent : foreground}]}>
                {task.sequential ? '✓ 顺序下载' : '顺序下载'}
              </Text>
            </Pressable>
          </>
        ) : null}

        {hasPlayableVideo ? (
          <Pressable
            testID={`play-task-${task.taskId}`}
            accessibilityRole="button"
            accessibilityLabel={`立即播放 ${task.title}`}
            onPress={() => onPlayTask(task)}
            style={[localStyles.actionBtn, {backgroundColor: accent}]}
          >
            <Text style={[localStyles.actionBtnText, {color: theme.onAccent}]}>立即播放</Text>
          </Pressable>
        ) : null}

        <Pressable
          testID={`remove-task-${task.taskId}`}
          accessibilityRole="button"
          accessibilityLabel={`移除任务 ${task.title}`}
          onPress={() => onRequestRemove(task)}
          style={[localStyles.actionBtn, {backgroundColor: theme.dangerSoft}]}
        >
          <Text style={[localStyles.actionBtnText, {color: theme.danger}]}>移除</Text>
        </Pressable>
      </View>
    </View>
  );
});

/** Isolates 1Hz download state updates inside the Explore tab subtree so App.tsx stays responsive. */
export function ExploreDownloadsTabHost({
  dark,
  foreground,
  secondary,
  accent,
  wide = false,
  initialSearchRequest,
  onConsumeSearchRequest,
  onPlayDownloadedTask,
}: {
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  wide?: boolean;
  initialSearchRequest?: {query: string; seq: number} | null;
  onConsumeSearchRequest?: () => void;
  onPlayDownloadedTask: (task: DownloadTaskSnapshot) => void;
}) {
  const controller = useDownloadController({
    onDownloadCompleted: () => undefined,
  });
  const handledSeqRef = useRef(0);
  const {searchForTitle} = controller;

  useEffect(() => {
    if (initialSearchRequest && initialSearchRequest.seq !== handledSeqRef.current) {
      handledSeqRef.current = initialSearchRequest.seq;
      searchForTitle(initialSearchRequest.query);
      onConsumeSearchRequest?.();
    }
  }, [initialSearchRequest, onConsumeSearchRequest, searchForTitle]);

  return (
    <ExploreDownloadsPage
      dark={dark}
      foreground={foreground}
      secondary={secondary}
      accent={accent}
      wide={wide}
      controller={controller}
      onPlayDownloadedTask={onPlayDownloadedTask}
    />
  );
}

/** Multi-protocol resource search and download manager tab. */
export function ExploreDownloadsPage({
  dark,
  foreground,
  secondary,
  accent,
  wide = false,
  controller,
  onPlayDownloadedTask,
}: {
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  wide?: boolean;
  controller: DownloadController;
  onPlayDownloadedTask: (task: DownloadTaskSnapshot) => void;
}) {
  const theme = getOrvexTheme(dark);
  const [draftQuery, setDraftQuery] = useState(controller.searchQuery);
  const [visibleResultCount, setVisibleResultCount] = useState(SEARCH_PAGE_SIZE);
  const [relinkDrafts, setRelinkDrafts] = useState<Record<string, string>>({});
  const [queueSettingsExpanded, setQueueSettingsExpanded] = useState(false);

  useEffect(() => {
    setDraftQuery(controller.searchQuery);
  }, [controller.searchQuery]);

  useEffect(() => {
    setVisibleResultCount(SEARCH_PAGE_SIZE);
  }, [controller.searchResults]);

  const tasks = controller.snapshot.tasks;
  const config = controller.snapshot.config;
  const activeCount = tasks.filter(t => t.state === 'downloading' || t.state === 'metadata' || t.state === 'queued').length;
  const enabledSourceCount = controller.sources.filter(s => s.enabled).length;
  const queueLabel = activeCount > 0 ? `下载队列 (${activeCount})` : `下载队列 (${tasks.length})`;

  const visibleResults = useMemo(
    () => controller.searchResults.slice(0, visibleResultCount),
    [controller.searchResults, visibleResultCount],
  );
  const remainingCount = Math.max(0, controller.searchResults.length - visibleResults.length);

  const submitSearch = useCallback(() => {
    controller.setSearchQuery(draftQuery);
    controller.runSearch(draftQuery).catch(() => undefined);
  }, [controller, draftQuery]);

  const handleStartResultDownload = useCallback((item: SearchResultItem) => {
    controller.startSearchResultDownload(item).catch(() => undefined);
  }, [controller]);

  const confirmRemoveTask = useCallback((task: DownloadTaskSnapshot) => {
    const remoteKind = task.remoteBackendId
      ? controller.remoteBackends.find(b => b.id === task.remoteBackendId)?.kind
      : undefined;
    const supportsFileDeletion = !remoteKind || remoteKind === 'qbittorrent' || remoteKind === 'thunder';
    Alert.alert(
      '移除下载任务',
      supportsFileDeletion ? `选择移除「${task.title}」的方式：` : `确认从远程队列移除「${task.title}」的记录？`,
      supportsFileDeletion
        ? [
            {text: '取消', style: 'cancel'},
            {
              text: '仅移除记录',
              onPress: () => {
                controller.removeTask(task.taskId, false).catch(() => undefined);
              },
            },
            {
              text: '删除任务与文件',
              style: 'destructive',
              onPress: () => {
                controller.removeTask(task.taskId, true).catch(() => undefined);
              },
            },
          ]
        : [
            {text: '取消', style: 'cancel'},
            {
              text: '仅移除记录',
              style: 'destructive',
              onPress: () => {
                controller.removeTask(task.taskId, false).catch(() => undefined);
              },
            },
          ],
    );
  }, [controller]);

  const handleTogglePause = useCallback((taskId: string, isRunning: boolean) => {
    (isRunning ? controller.pauseTask(taskId) : controller.resumeTask(taskId)).catch(() => undefined);
  }, [controller]);

  const handleOpenFiles = useCallback((taskId: string) => {
    controller.setFilePickerTaskId(taskId);
  }, [controller]);

  const handleToggleSequential = useCallback((taskId: string, nextSequential: boolean) => {
    controller.setSequential(taskId, nextSequential).catch(() => undefined);
  }, [controller]);

  const handleRelinkDraftChange = useCallback((taskId: string, val: string) => {
    setRelinkDrafts(prev => ({...prev, [taskId]: val}));
  }, []);

  const handleRelinkSubmit = useCallback((taskId: string, val: string) => {
    controller.relinkTask(taskId, val).then(ok => {
      if (ok) {
        setRelinkDrafts(prev => {
          const next = {...prev};
          delete next[taskId];
          return next;
        });
      }
    }).catch(() => undefined);
  }, [controller]);

  const handleAutoRelink = useCallback((taskId: string) => {
    controller.autoRelinkTask(taskId).catch(() => undefined);
  }, [controller]);

  const filePickerOpen = Boolean(controller.filePickerTask || controller.pendingTorrentDraft);
  const activeTargetLabel = controller.activeRemoteBackend
    ? (controller.activeRemoteBackend.kind === 'openlist'
      ? `云离线 · ${controller.activeRemoteBackend.name}${controller.activeRemoteBackend.offlineTool ? ` (${controller.activeRemoteBackend.offlineTool})` : ''}`
      : `远端 · ${controller.activeRemoteBackend.name}`)
    : '本机多引擎';

  return (
    <View style={styles.pageBody}>
      <PageHeaderV2
        title="探索"
        titleTestID="explore-page-title"
        subtitle={`${enabledSourceCount} 个搜索源已启用 · ${activeCount} 个进行中`}
        dark={dark}
        right={
          <TopActionCapsule
            dark={dark}
            items={[
              {
                key: 'manual-import',
                label: '添加磁力或链接',
                symbolName: 'link',
                tintHex: foreground,
                testID: 'explore-manual-import-btn',
                onPress: () => controller.setManualImportVisible(true),
              },
              {
                key: 'remote-backends',
                label: '远端后端与 OpenList 网盘',
                symbolName: 'rectangle.stack',
                tintHex: foreground,
                testID: 'explore-backends-btn',
                onPress: () => controller.setBackendsModalVisible(true),
              },
              {
                key: 'search-sources',
                label: '管理检索源',
                symbolName: 'slider.horizontal.3',
                tintHex: foreground,
                testID: 'explore-sources-btn',
                onPress: () => controller.setSourcesModalVisible(true),
              },
            ]}
          />
        }
      />

      <SegmentedControlV2
        options={[
          {value: 'search', label: '资源搜索', testID: 'explore-segment-search'},
          {value: 'queue', label: queueLabel, testID: 'explore-segment-queue'},
        ]}
        value={controller.segment}
        dark={dark}
        onChange={controller.setSegment}
      />

      {controller.segment === 'search' ? (
        <View style={localStyles.sectionStack}>
          <View style={[localStyles.searchBar, {backgroundColor: theme.surface, borderColor: theme.separator}]}>
            <OrvexSymbol
              accessibilityElementsHidden
              importantForAccessibility="no"
              symbolName="magnifyingglass"
              pointSize={18}
              weight={2}
              tintHex={secondary}
              style={localStyles.searchGlyph}
            />
            <TextInput
              testID="explore-search-input"
              value={draftQuery}
              onChangeText={setDraftQuery}
              onSubmitEditing={submitSearch}
              placeholder="搜索番剧、字幕组、剧场版或分辨率…"
              placeholderTextColor={secondary}
              returnKeyType="search"
              autoCorrect={false}
              style={[localStyles.searchInput, {color: foreground}]}
            />
            <Pressable
              testID="explore-search-submit"
              accessibilityRole="button"
              accessibilityLabel="搜索资源"
              onPress={submitSearch}
              style={[localStyles.searchButton, {backgroundColor: accent}]}
            >
              <Text style={[localStyles.searchButtonText, {color: theme.onAccent}]}>搜索</Text>
            </Pressable>
          </View>

          <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={localStyles.chipsRow}>
            <FilterChipV2
              testID="explore-target-chip"
              label={`下载目标: ${activeTargetLabel}`}
              selected={Boolean(controller.activeRemoteBackend)}
              dark={dark}
              onPress={() => controller.setBackendsModalVisible(true)}
            />
            {SORT_OPTIONS.map(opt => (
              <FilterChipV2
                key={opt.value}
                testID={`explore-sort-${opt.value}`}
                label={opt.label}
                selected={controller.sortMode === opt.value}
                dark={dark}
                onPress={() => {
                  controller.setSearchQuery(draftQuery);
                  controller.changeSortMode(opt.value);
                }}
              />
            ))}
          </ScrollView>

          {controller.searchStatuses.length > 0 ? (
            <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={localStyles.statusRow}>
              {controller.searchStatuses.map(status => (
                <View
                  key={status.sourceId}
                  style={[
                    localStyles.statusPill,
                    {backgroundColor: status.ok ? theme.surfaceSecondary : theme.dangerSoft},
                  ]}
                >
                  <Text
                    style={[
                      localStyles.statusText,
                      {color: status.ok ? secondary : theme.danger},
                    ]}
                  >
                    {status.ok ? `${status.sourceName}: ${status.count} 条` : `${status.sourceName}: ${status.error ?? '失败'}`}
                  </Text>
                </View>
              ))}
            </ScrollView>
          ) : null}

          {controller.searching ? (
            <View style={[localStyles.card, {backgroundColor: theme.surface}]}>
              <View style={localStyles.loadingRow}>
                <ActivityIndicator color={accent} />
                <Text style={[localStyles.mutedBody, {color: secondary}]}>正在并发检索已启用的数据源…</Text>
              </View>
            </View>
          ) : visibleResults.length > 0 ? (
            <>
              <View style={wide ? localStyles.wideGrid : localStyles.sectionStack}>
                {visibleResults.map(item => (
                  <SearchResultCard
                    key={item.id}
                    item={item}
                    dark={dark}
                    wide={wide}
                    foreground={foreground}
                    secondary={secondary}
                    accent={accent}
                    starting={controller.startingResultId === item.id}
                    onStartDownload={handleStartResultDownload}
                  />
                ))}
              </View>
              {remainingCount > 0 ? (
                <Pressable
                  testID="explore-load-more-results"
                  accessibilityRole="button"
                  accessibilityLabel="加载更多搜索结果"
                  onPress={() => setVisibleResultCount(n => n + SEARCH_PAGE_SIZE)}
                  style={[localStyles.loadMoreBtn, {backgroundColor: theme.fill}]}
                >
                  <Text style={[localStyles.secondaryBtnText, {color: foreground}]}>
                    加载更多结果（剩余 {remainingCount} 条）
                  </Text>
                </Pressable>
              ) : null}
            </>
          ) : (
            <View style={[localStyles.card, {backgroundColor: theme.surface}, !dark && localStyles.lightShadow]}>
              <Text style={[localStyles.cardTitle, {color: foreground}]}>搜索或直接导入资源</Text>
              <Text style={[localStyles.mutedBody, {color: secondary}]}>
                支持内置 Mikan / Nyaa / DMHY 预设、Torznab（Jackett / Prowlarr）及自定义 JSON 源；也可直接粘贴磁力链接或选择本地 `.torrent` 种子文件。
              </Text>
              <View style={localStyles.emptyActions}>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="粘贴链接或选择种子"
                  onPress={() => controller.setManualImportVisible(true)}
                  style={[localStyles.secondaryBtn, {backgroundColor: theme.accentSoft}]}
                >
                  <Text style={[localStyles.secondaryBtnText, {color: accent}]}>粘贴链接 / 导入种子</Text>
                </Pressable>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="配置资源搜索源"
                  onPress={() => controller.setSourcesModalVisible(true)}
                  style={[localStyles.secondaryBtn, {backgroundColor: theme.fill}]}
                >
                  <Text style={[localStyles.secondaryBtnText, {color: foreground}]}>管理搜索源</Text>
                </Pressable>
              </View>
            </View>
          )}
        </View>
      ) : (
        <View style={localStyles.sectionStack}>
          {!controller.snapshot.supported ? (
            <View style={[localStyles.card, {backgroundColor: theme.surfaceSecondary}]}>
              <Text style={[localStyles.cardTitle, {color: foreground}]}>原生下载引擎未就绪</Text>
              <Text style={[localStyles.mutedBody, {color: secondary}]}>
                当前运行环境缺少原生 `OrvexDownloadBridge` 模块，请在已签名打包的 iOS/iPadOS 真机中使用完整 BT 与断点下载能力。
              </Text>
            </View>
          ) : null}

          {tasks.length === 0 ? (
            <View style={[localStyles.card, {backgroundColor: theme.surface}, !dark && localStyles.lightShadow]}>
              <Text style={[localStyles.cardTitle, {color: foreground}]}>下载队列为空</Text>
              <Text style={[localStyles.mutedBody, {color: secondary}]}>
                从「资源搜索」选择资源，或直接添加磁力链接 / `.torrent` / HTTP 直链。所有完成文件会自动写入受管下载目录并入库。
              </Text>
              <View style={localStyles.emptyActions}>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="打开资源搜索"
                  onPress={() => controller.setSegment('search')}
                  style={[localStyles.secondaryBtn, {backgroundColor: theme.accentSoft}]}
                >
                  <Text style={[localStyles.secondaryBtnText, {color: accent}]}>去搜索资源</Text>
                </Pressable>
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="手动导入下载任务"
                  onPress={() => controller.setManualImportVisible(true)}
                  style={[localStyles.secondaryBtn, {backgroundColor: theme.fill}]}
                >
                  <Text style={[localStyles.secondaryBtnText, {color: foreground}]}>添加下载</Text>
                </Pressable>
              </View>
            </View>
          ) : (
            tasks.map(task => (
              <DownloadTaskCard
                key={task.taskId}
                task={task}
                dark={dark}
                foreground={foreground}
                secondary={secondary}
                accent={accent}
                relinkValue={relinkDrafts[task.taskId] ?? ''}
                onRelinkDraftChange={handleRelinkDraftChange}
                onRelinkSubmit={handleRelinkSubmit}
                onAutoRelink={handleAutoRelink}
                onTogglePause={handleTogglePause}
                onOpenFiles={handleOpenFiles}
                onToggleSequential={handleToggleSequential}
                onPlayTask={onPlayDownloadedTask}
                onRequestRemove={confirmRemoveTask}
              />
            ))
          )}

          <View style={[localStyles.card, {backgroundColor: theme.surface}, !dark && localStyles.lightShadow]}>
            <Pressable
              testID="explore-queue-settings-toggle"
              accessibilityRole="button"
              accessibilityLabel={queueSettingsExpanded ? '收起队列设置' : '展开队列设置'}
              onPress={() => setQueueSettingsExpanded(prev => !prev)}
              style={localStyles.switchRow}
            >
              <View style={localStyles.switchCopy}>
                <Text style={[localStyles.settingTitle, {color: foreground}]}>队列与传输设置</Text>
                <Text style={[localStyles.metaLine, {color: secondary}]}>
                  {`${config.keepAwake ? '常亮开启' : '常亮关闭'} · 下载 ${config.downloadLimitKbps > 0 ? `${Math.round(config.downloadLimitKbps / 1024 * 10) / 10}M/s` : '不限'} · ${config.httpMaxSegments ?? 8} 并发`}
                </Text>
              </View>
              <Text style={[localStyles.secondaryBtnText, {color: accent}]}>
                {queueSettingsExpanded ? '收起' : '展开'}
              </Text>
            </Pressable>
            {queueSettingsExpanded ? (
              <>
                <View style={localStyles.switchRow}>
                  <View style={localStyles.switchCopy}>
                    <Text style={[localStyles.settingTitle, {color: foreground}]}>下载时保持屏幕常亮</Text>
                    <Text style={[localStyles.metaLine, {color: secondary}]}>适合大文件连续 BT 下载，避免锁屏中断</Text>
                  </View>
                  <Switch
                    testID="explore-keep-awake-switch"
                    value={config.keepAwake}
                    onValueChange={keepAwake => {
                      controller.updateConfig({...config, keepAwake}).catch(() => undefined);
                    }}
                  />
                </View>

                <View style={localStyles.limitBlock}>
                  <Text style={[localStyles.limitLabel, {color: secondary}]}>下载限速</Text>
                  <View style={localStyles.limitRow}>
                    {DOWNLOAD_LIMIT_OPTIONS.map(opt => (
                      <FilterChipV2
                        key={`dl-${opt.kbps}`}
                        label={opt.label}
                        selected={config.downloadLimitKbps === opt.kbps}
                        dark={dark}
                        onPress={() => {
                          controller.updateConfig({...config, downloadLimitKbps: opt.kbps}).catch(() => undefined);
                        }}
                      />
                    ))}
                  </View>
                </View>

                <View style={localStyles.limitBlock}>
                  <Text style={[localStyles.limitLabel, {color: secondary}]}>上传限速</Text>
                  <View style={localStyles.limitRow}>
                    {UPLOAD_LIMIT_OPTIONS.map(opt => (
                      <FilterChipV2
                        key={`ul-${opt.kbps}`}
                        label={opt.label}
                        selected={config.uploadLimitKbps === opt.kbps}
                        dark={dark}
                        onPress={() => {
                          controller.updateConfig({...config, uploadLimitKbps: opt.kbps}).catch(() => undefined);
                        }}
                      />
                    ))}
                  </View>
                </View>

                <View style={localStyles.limitBlock}>
                  <Text style={[localStyles.limitLabel, {color: secondary}]}>HTTP 多分片并发（支持动态窃取）</Text>
                  <View style={localStyles.limitRow}>
                    {HTTP_SEGMENT_OPTIONS.map(opt => (
                      <FilterChipV2
                        key={`seg-${opt.segments}`}
                        label={opt.label}
                        selected={(config.httpMaxSegments ?? 8) === opt.segments}
                        dark={dark}
                        onPress={() => {
                          controller.updateConfig({...config, httpMaxSegments: opt.segments}).catch(() => undefined);
                        }}
                      />
                    ))}
                  </View>
                </View>
              </>
            ) : null}
          </View>
        </View>
      )}

      {filePickerOpen ? (
        <DownloadFilePickerModal
          visible
          dark={dark}
          task={controller.filePickerTask}
          torrentDraft={controller.pendingTorrentDraft}
          onConfirmTaskFiles={(taskId, priorities) => {
            controller.applyTaskFilePriorities(taskId, priorities).catch(() => undefined);
          }}
          onConfirmTorrentDraft={(priorities, sequential) => {
            controller.confirmTorrentDraft(priorities, sequential).catch(() => undefined);
          }}
          onClose={() => {
            controller.setFilePickerTaskId(null);
            controller.setPendingTorrentDraft(null);
          }}
        />
      ) : null}

      {controller.manualImportVisible ? (
        <ManualImportModal
          visible
          dark={dark}
          onSubmitLink={controller.submitManualLink}
          onPickLocalTorrent={() => {
            controller.pickLocalTorrentFile().catch(() => undefined);
          }}
          onClose={() => controller.setManualImportVisible(false)}
        />
      ) : null}

      {controller.sourcesModalVisible ? (
        <SearchSourcesModal
          visible
          dark={dark}
          sources={controller.sources}
          onSaveSources={controller.updateSources}
          onResetDefaults={controller.restoreDefaultSources}
          onClose={() => controller.setSourcesModalVisible(false)}
        />
      ) : null}

      {controller.backendsModalVisible ? (
        <RemoteBackendsModal
          visible
          dark={dark}
          backends={controller.remoteBackends}
          dispatchTarget={controller.dispatchTarget}
          onSelectDispatchTarget={controller.setDispatchTarget}
          onSaveBackends={controller.updateRemoteBackends}
          onPullOpenListFile={controller.pullOpenListFileToLocal}
          onClose={() => controller.setBackendsModalVisible(false)}
        />
      ) : null}
    </View>
  );
}

const localStyles = StyleSheet.create({
  sectionStack: {gap: orvexSpace[3]},
  wideGrid: {flexDirection: 'row', flexWrap: 'wrap', gap: orvexSpace[3]},
  wideCard: {width: '48.8%'},
  searchBar: {
    flexDirection: 'row',
    alignItems: 'center',
    borderWidth: 1,
    borderRadius: orvexRadius.capsule,
    paddingLeft: 14,
    paddingRight: 6,
    paddingVertical: 6,
    gap: 8,
  },
  searchGlyph: {width: 20, height: 20},
  searchInput: {...orvexType.subhead, flex: 1, paddingVertical: 6},
  searchButton: {borderRadius: orvexRadius.capsule, paddingHorizontal: 14, paddingVertical: 8},
  searchButtonText: {...orvexType.footnote, fontWeight: '600'},
  chipsRow: {gap: 8, paddingVertical: 2},
  statusRow: {gap: 8},
  statusPill: {borderRadius: orvexRadius.capsule, paddingHorizontal: 10, paddingVertical: 4},
  statusText: {...orvexType.caption, fontWeight: '500'},
  card: {borderRadius: orvexRadius.l, padding: orvexSpace[3], gap: 10},
  lightShadow: {
    shadowColor: orvexLightPalette.label,
    shadowOpacity: 0.06,
    shadowRadius: 10,
    shadowOffset: {width: 0, height: 3},
  },
  loadingRow: {flexDirection: 'row', alignItems: 'center', gap: 10},
  cardTopRow: {flexDirection: 'row', alignItems: 'flex-start', justifyContent: 'space-between', gap: 10},
  cardTitle: {...orvexType.subhead, flex: 1, fontWeight: '600', lineHeight: 20},
  downloadBtn: {borderRadius: orvexRadius.capsule, paddingHorizontal: 14, paddingVertical: 7},
  downloadBtnText: {...orvexType.footnote, fontWeight: '700'},
  badgeRow: {flexDirection: 'row', flexWrap: 'wrap', gap: 6},
  badge: {borderRadius: orvexRadius.xs, paddingHorizontal: 8, paddingVertical: 3},
  badgeText: {...orvexType.caption2, fontWeight: '600'},
  metaLine: {...orvexType.caption, lineHeight: 17},
  mutedBody: {...orvexType.footnote, lineHeight: 19},
  errorLine: {...orvexType.caption, lineHeight: 17, fontWeight: '500'},
  emptyActions: {flexDirection: 'row', flexWrap: 'wrap', gap: 10, marginTop: 4},
  secondaryBtn: {borderRadius: orvexRadius.capsule, paddingHorizontal: 14, paddingVertical: 8},
  secondaryBtnText: {...orvexType.footnote, fontWeight: '600'},
  loadMoreBtn: {borderRadius: orvexRadius.capsule, paddingVertical: 11, alignItems: 'center', justifyContent: 'center'},
  switchRow: {flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 12},
  switchCopy: {flex: 1, gap: 2},
  settingTitle: {...orvexType.footnote, fontWeight: '600'},
  limitBlock: {gap: 6},
  limitLabel: {...orvexType.caption, fontWeight: '500'},
  limitRow: {flexDirection: 'row', flexWrap: 'wrap', gap: 8},
  progressTrack: {height: 6, borderRadius: orvexRadius.hair, overflow: 'hidden'},
  progressFill: {height: '100%', borderRadius: orvexRadius.hair},
  relinkBox: {borderRadius: orvexRadius.s, borderWidth: 1, padding: 10, gap: 8},
  relinkRow: {flexDirection: 'row', alignItems: 'center', gap: 8},
  relinkInput: {...orvexType.footnote, flex: 1, borderRadius: orvexRadius.s, borderWidth: 1, paddingHorizontal: 10, paddingVertical: 7},
  taskActions: {flexDirection: 'row', flexWrap: 'wrap', gap: 8, marginTop: 2},
  actionBtn: {borderRadius: orvexRadius.capsule, paddingHorizontal: 12, paddingVertical: 7},
  actionBtnText: {...orvexType.caption, fontWeight: '600'},
});
