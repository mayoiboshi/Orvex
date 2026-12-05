import React, {useEffect, useRef, useState} from 'react';
import {getOrvexTheme, orvexDarkPalette, orvexLightPalette, orvexRadius, orvexType} from '../ui/designTokens';
import {SheetHeaderV2} from '../ui/V2Chrome';
import {
  AccessibilityInfo,
  ActivityIndicator,
  Image,
  Modal,
  Platform,
  Pressable,
  ScrollView,
  StyleSheet,
  Text,
  TextInput,
  View,
} from 'react-native';
import {useSafeAreaInsets} from 'react-native-safe-area-context';
import {parseAnimeFilename} from '../media/animeFilename';
import type {ImportedMedia} from '../media/libraryState';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import type {AnimeMetadataRecord, AnimeSubject} from './animeModels';
import type {MetadataController} from './metadataController';
import {allowedBangumiPosterUrl} from './metadataLibrary';

type Props = {
  visible: boolean;
  media: ImportedMedia[];
  records: Record<string, AnimeMetadataRecord>;
  controller: MetadataController;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  onClose: () => void;
};

const PAGE_SIZE = 3;
const METADATA_TOAST_MS = 3200;

type MetadataToast = {id: number; title: string; detail: string};

function buildCandidatePageCache(items: AnimeSubject[], startPage = 0): Record<number, AnimeSubject[]> {
  if (items.length === 0) return {};
  const cache: Record<number, AnimeSubject[]> = {};
  for (let i = 0; i < items.length; i += PAGE_SIZE) {
    cache[startPage + Math.floor(i / PAGE_SIZE)] = items.slice(i, i + PAGE_SIZE);
  }
  return cache;
}

export function AnimeMetadataSheet({visible, media, records, controller, dark, foreground, secondary, accent, onClose}: Props) {
  const insets = useSafeAreaInsets();
  const request = useRef<AbortController | null>(null);
  const queryRevision = useRef(0);
  const sheetEpoch = useRef(0);
  const mediaKey = media.map(item => item.id).join('|');
  const initialQuery = media[0]
    ? records[media[0].id]?.query || parseAnimeFilename(media[0].name).title.trim()
    : '';
  const existing = media.map(item => records[item.id]).find(record => record !== undefined);
  const openContentRef = useRef({query: initialQuery, candidates: existing?.candidates ?? []});
  openContentRef.current = {query: initialQuery, candidates: existing?.candidates ?? []};
  const [query, setQuery] = useState(initialQuery);
  const [manualId, setManualId] = useState('');
  const [pageCache, setPageCache] = useState<Record<number, AnimeSubject[]>>(() =>
    buildCandidatePageCache(openContentRef.current.candidates),
  );
  const [pageIndex, setPageIndex] = useState(0);
  const [total, setTotal] = useState<number | null>(() =>
    openContentRef.current.candidates.length > 0 ? openContentRef.current.candidates.length : null,
  );
  const [exhaustedAtEnd, setExhaustedAtEnd] = useState(false);
  const [searched, setSearched] = useState(false);
  const [busy, setBusy] = useState(false);
  const [loadingPage, setLoadingPage] = useState(false);
  const [error, setError] = useState('');
  const [toast, setToast] = useState<MetadataToast | null>(null);
  const toastSeq = useRef(0);
  const [posterFailures, setPosterFailures] = useState<Record<number, boolean>>({});

  function showToast(title: string, detail: string) {
    toastSeq.current += 1;
    setToast({id: toastSeq.current, title, detail});
  }

  useEffect(() => {
    if (!toast) return;
    const announcement = toast.detail ? `${toast.title}。${toast.detail}` : toast.title;
    if (Platform.OS === 'ios') AccessibilityInfo.announceForAccessibility(announcement);
    const timer = setTimeout(() => {
      setToast(current => (current?.id === toast.id ? null : current));
    }, METADATA_TOAST_MS);
    return () => clearTimeout(timer);
  }, [toast]);

  useEffect(() => {
    sheetEpoch.current += 1;
    if (!visible) return;
    request.current?.abort();
    request.current = null;
    setBusy(false);
    setLoadingPage(false);
    queryRevision.current += 1;
    const initialCandidates = openContentRef.current.candidates;
    setQuery(openContentRef.current.query);
    setPageCache(buildCandidatePageCache(initialCandidates));
    setPageIndex(0);
    setTotal(initialCandidates.length > 0 ? initialCandidates.length : null);
    setExhaustedAtEnd(false);
    setSearched(false);
    setError('');
    setToast(null);
    setManualId('');
    return () => {
      request.current?.abort();
      request.current = null;
    };
  }, [visible, mediaKey]);

  function beginRequest(): AbortController {
    request.current?.abort();
    const next = new AbortController();
    request.current = next;
    return next;
  }

  function changeQuery(value: string) {
    queryRevision.current += 1;
    setQuery(value);
    setPageCache({});
    setPageIndex(0);
    setTotal(null);
    setExhaustedAtEnd(false);
    setLoadingPage(false);
    setSearched(false);
    setError('');
  }

  async function search() {
    const title = query.trim();
    if (title.length < 2) { setError('请输入至少两个字符的作品标题。'); return; }
    const active = beginRequest();
    const revision = queryRevision.current;
    setBusy(true); setLoadingPage(false); setError(''); setToast(null);
    setExhaustedAtEnd(false);
    setSearched(true);
    try {
      const hasPagedSearch = typeof controller.searchSubjectsPage === 'function';
      if (hasPagedSearch) {
        const page = await controller.searchSubjectsPage!(title, {limit: PAGE_SIZE, offset: 0}, active.signal);
        if (!active.signal.aborted && request.current === active && queryRevision.current === revision && query.trim() === title) {
          setPageCache(buildCandidatePageCache(page.data));
          setPageIndex(0);
          setTotal(page.total);
          setExhaustedAtEnd(page.data.length < PAGE_SIZE || (page.data.length % PAGE_SIZE) !== 0);
        }
      } else {
        const items = await controller.searchSubjects(title, active.signal);
        if (!active.signal.aborted && request.current === active && queryRevision.current === revision && query.trim() === title) {
          setPageCache(buildCandidatePageCache(items));
          setPageIndex(0);
          setTotal(items.length);
          setExhaustedAtEnd(true);
        }
      }
    } catch (value) {
      if (!active.signal.aborted && request.current === active && queryRevision.current === revision) setError(value instanceof Error ? value.message : '搜索失败，请重试。');
    } finally {
      if (request.current === active) { request.current = null; setBusy(false); }
    }
  }

  async function goToPage(targetPage: number) {
    if (targetPage < 0 || busy || loadingPage) return;
    if (pageCache[targetPage]) {
      setPageIndex(targetPage);
      setError('');
      return;
    }
    const title = query.trim();
    if (title.length < 2 || typeof controller.searchSubjectsPage !== 'function') return;
    const active = beginRequest();
    const revision = queryRevision.current;
    setLoadingPage(true); setError('');
    try {
      const page = await controller.searchSubjectsPage(
        title,
        {limit: PAGE_SIZE, offset: targetPage * PAGE_SIZE},
        active.signal,
      );
      if (!active.signal.aborted && request.current === active && queryRevision.current === revision && query.trim() === title) {
        if (page.data.length === 0) {
          setTotal(currentTotal => currentTotal ?? targetPage * PAGE_SIZE);
          setExhaustedAtEnd(true);
          return;
        }
        setPageCache(current => ({...current, ...buildCandidatePageCache(page.data, targetPage)}));
        setPageIndex(targetPage);
        if (page.total !== null) setTotal(page.total);
        setExhaustedAtEnd(page.data.length < PAGE_SIZE || (page.data.length % PAGE_SIZE) !== 0);
      }
    } catch (value) {
      if (!active.signal.aborted && request.current === active && queryRevision.current === revision) {
        setError(value instanceof Error ? value.message : '翻页加载失败，请重试。');
      }
    } finally {
      if (request.current === active) { request.current = null; setLoadingPage(false); }
    }
  }

  async function choose(subject: AnimeSubject) {
    const epoch = sheetEpoch.current;
    const active = beginRequest();
    setBusy(true); setError(''); setToast(null);
    try {
      const full = await controller.getSubject(subject.id, active.signal);
      if (active.signal.aborted || epoch !== sheetEpoch.current) return;
      await confirmSubject(full, epoch);
    } catch (value) {
      if (!active.signal.aborted && epoch === sheetEpoch.current) setError(value instanceof Error ? value.message : '保存关联失败。');
    } finally {
      if (request.current === active) { request.current = null; setBusy(false); }
    }
  }

  async function confirmSubject(subject: AnimeSubject, epoch = sheetEpoch.current) {
    const result = await controller.confirmMany(media.map(item => item.id), subject);
    if (epoch !== sheetEpoch.current) return;
    if (result.appliedCount === 0) {
      showToast('关联未更改', `${result.preservedManualCount} 个已有单独人工选择的视频保持原关联。`);
      return;
    }
    const detail = result.preservedManualCount > 0
      ? `已关联 ${result.appliedCount} 个视频；${result.preservedManualCount} 个已有单独人工选择的视频保持原关联。`
      : `已将 ${result.appliedCount} 个视频关联到此作品。`;
    showToast(`已关联：${subject.nameCn || subject.name}`, detail);
  }

  async function lookupManualId() {
    const id = Number(manualId.trim());
    if (!Number.isSafeInteger(id) || id <= 0) { setError('请输入有效的 Bangumi subject ID。'); return; }
    const epoch = sheetEpoch.current;
    const active = beginRequest();
    setBusy(true); setError('');
    try {
      const subject = await controller.getSubject(id, active.signal);
      if (active.signal.aborted || epoch !== sheetEpoch.current) return;
      await confirmSubject(subject, epoch);
    } catch (value) {
      if (!active.signal.aborted && epoch === sheetEpoch.current) setError(value instanceof Error ? value.message : '读取作品资料失败。');
    } finally {
      if (request.current === active) { request.current = null; setBusy(false); }
    }
  }

  async function ignore() {
    const epoch = sheetEpoch.current;
    request.current?.abort();
    request.current = null;
    setBusy(true); setError('');
    try {
      const result = await controller.ignoreMany(media.map(item => item.id));
      if (epoch !== sheetEpoch.current) return;
      if (result.appliedCount === 0) {
        showToast('关联未更改', `${result.preservedManualCount} 个已有单独人工选择的视频保持不变。`);
        return;
      }
      const detail = result.preservedManualCount > 0
        ? `已取消 ${result.appliedCount} 个视频的关联；${result.preservedManualCount} 个已有单独人工选择的视频保持不变。`
        : `已取消 ${result.appliedCount} 个视频的作品关联。`;
      showToast('已取消关联', detail);
    } catch (value) {
      if (epoch === sheetEpoch.current) setError(value instanceof Error ? value.message : '保存失败，关联未更改。');
    } finally {
      if (epoch === sheetEpoch.current) setBusy(false);
    }
  }

  async function retryCurrent() {
    if (media.length !== 1) return;
    setError('');
    try { await controller.retry(media[0].id); }
    catch (value) { setError(value instanceof Error ? value.message : '重试失败。'); }
  }

  const label = media.length > 1 ? `此分组（${media.length} 个视频）` : '此视频';
  const statusText: Record<AnimeMetadataRecord['status'], string> = {
    queued: '等待自动匹配', matched: '已关联 Bangumi 作品', needsReview: '需要确认候选',
    notFound: '未找到精确匹配', failed: '上次读取失败', ignored: '已忽略自动匹配',
  };
  const currentResults = pageCache[pageIndex] ?? [];
  const matchedSubjectId = existing?.status === 'matched' ? existing.subject?.id ?? null : null;
  const totalPages = total !== null && total > 0 ? Math.max(1, Math.ceil(total / PAGE_SIZE)) : null;
  const hasPrev = pageIndex > 0;
  const hasNext = Boolean(pageCache[pageIndex + 1]) || (
    totalPages !== null
      ? pageIndex + 1 < totalPages
      : !exhaustedAtEnd && currentResults.length >= PAGE_SIZE
  );
  const theme = getOrvexTheme(dark);
  const showPagination = currentResults.length > 0 && (hasPrev || hasNext);

  return (
    <Modal animationType="slide" presentationStyle="pageSheet" visible={visible} onRequestClose={onClose}>
      <View style={[styles.root, dark ? styles.rootDark : styles.rootLight, {paddingBottom: Math.max(insets.bottom, 12)}]}>
        <OrvexGlassSurface style={StyleSheet.absoluteFill} />
        <View style={{paddingTop: Math.max(insets.top, 12)}}>
          <SheetHeaderV2
            title="番剧资料"
            dark={dark}
            rightAction={{label: '完成', accessibilityLabel: '关闭番剧资料', onPress: onClose}}
          />
        </View>
        <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled" keyboardDismissMode="interactive" automaticallyAdjustKeyboardInsets>
          <Text style={[styles.scope, {color: foreground}]}>{label}</Text>
          {media.length > 1 ? <Text style={[styles.copy, {color: secondary}]}>确认或取消关联将作用于这个分组内的文件；已有单独人工选择的文件会保留原关联。</Text> : null}
          {media.length > 1 ? <Text style={[styles.copy, {color: secondary}]}>分组状态：{Object.entries(media.reduce<Record<string, number>>((counts, item) => {
            const status = records[item.id]?.status;
            if (status) counts[status] = (counts[status] ?? 0) + 1;
            return counts;
          }, {})).map(([status, count]) => `${statusText[status as AnimeMetadataRecord['status']]} ${count}`).join(' · ') || '暂无匹配记录'}</Text> : null}
          {existing ? (
            <View style={[styles.card, {backgroundColor: theme.fillSecondary}]}>
              <Text style={[styles.copyStrong, {color: foreground}]}>{statusText[existing.status]}</Text>
              {existing.subject ? <Text numberOfLines={2} style={[styles.copy, {color: secondary}]}>{existing.subject.nameCn || existing.subject.name} · Bangumi ID {existing.subject.id}</Text> : null}
              {existing.error ? <Text style={[styles.copy, {color: secondary}]}>{existing.error}</Text> : null}
              {existing.status === 'matched' ? <Text style={[styles.caption, {color: secondary}]}>匹配有误？可在下方按标题搜索或直接输入 Bangumi ID 更换关联。</Text> : null}
              {(existing.status === 'failed' || existing.status === 'notFound') && media.length === 1 ? <Pressable accessibilityRole="button" accessibilityLabel="重试此视频的自动匹配" onPress={retryCurrent} style={styles.retry}><Text style={[styles.copyStrong, {color: accent}]}>重试匹配</Text></Pressable> : null}
            </View>
          ) : null}
          <View style={styles.searchGroup}>
            <Text style={[styles.section, {color: foreground}]}>标题搜索 / Bangumi ID</Text>
            <View style={styles.searchRow}>
              <TextInput
                accessibilityLabel="Bangumi 作品标题"
                value={query}
                onChangeText={changeQuery}
                placeholder="中文名 / 原名 / 别名"
                placeholderTextColor={secondary}
                returnKeyType="search"
                onSubmitEditing={search}
                style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
              />
              <Pressable accessibilityRole="button" accessibilityLabel="搜索 Bangumi" disabled={busy || loadingPage} onPress={search} style={[styles.searchButton, {backgroundColor: accent}]}>
                <Text style={styles.searchButtonText}>搜索</Text>
              </Pressable>
            </View>
            <View style={styles.searchRow}>
              <TextInput
                accessibilityLabel="Bangumi subject ID"
                value={manualId}
                onChangeText={setManualId}
                keyboardType="number-pad"
                returnKeyType="go"
                onSubmitEditing={lookupManualId}
                placeholder="直接输入 Bangumi ID（例如 473832）"
                placeholderTextColor={secondary}
                style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]}
              />
              <Pressable accessibilityRole="button" accessibilityLabel="读取 subject ID" disabled={busy || loadingPage} onPress={lookupManualId} style={[styles.searchButton, styles.secondarySearchButton, dark ? styles.inputDark : styles.inputLight]}>
                <Text style={[styles.secondarySearchButtonText, {color: accent}]}>读取</Text>
              </Pressable>
            </View>
            <Text style={[styles.caption, {color: secondary}]}>仅查询整理后的片名或 ID，不上传视频、字幕或文件路径。</Text>
          </View>
          {busy ? <ActivityIndicator accessibilityLabel="正在读取 Bangumi 资料" color={accent} style={styles.spinner} /> : null}
          {error ? <Text accessibilityRole="alert" style={[styles.error, dark ? styles.errorDark : styles.errorLight]}>{error}</Text> : null}
          {currentResults.map(subject => {
            const posterUri = allowedBangumiPosterUrl(subject.posterUrl);
            const isMatched = matchedSubjectId === subject.id;
            return (
              <Pressable key={subject.id} accessibilityRole="button" accessibilityLabel={`选择 ${subject.nameCn || subject.name}`} accessibilityState={{selected: isMatched}} disabled={busy || loadingPage} onPress={() => choose(subject)} style={[styles.candidate, dark ? styles.candidateDark : styles.candidateLight, isMatched ? [styles.candidateMatched, {borderColor: accent}] : null]}>
                {posterUri && !posterFailures[subject.id] ? <Image source={{uri: posterUri}} onError={() => setPosterFailures(current => ({...current, [subject.id]: true}))} style={styles.posterImage} /> : <View style={[styles.posterFrame, styles.placeholder, dark ? styles.placeholderDark : styles.placeholderLight]}><Text style={[styles.caption, {color: secondary}]}>无海报</Text></View>}
                <View style={styles.candidateCopy}>
                  <Text numberOfLines={1} style={[styles.copyStrong, {color: foreground}]}>{subject.nameCn || subject.name}</Text>
                  {subject.nameCn && subject.nameCn !== subject.name ? <Text numberOfLines={1} style={[styles.caption, {color: secondary}]}>{subject.name}</Text> : null}
                  <Text numberOfLines={1} style={[styles.caption, {color: secondary}]}>{[subject.platform, subject.date, subject.totalEpisodes ? `${subject.totalEpisodes} 集` : '集数未知'].filter(Boolean).join(' · ')}</Text>
                  <Text numberOfLines={1} style={[styles.caption, {color: secondary}]}>Bangumi · ID {subject.id}</Text>
                </View>
                {isMatched ? (
                  <View accessibilityLabel={`当前已关联 ${subject.nameCn || subject.name}`} style={[styles.matchedBadge, {backgroundColor: accent}]}>
                    <Text style={styles.matchedBadgeText}>✓ 当前</Text>
                  </View>
                ) : null}
              </Pressable>
            );
          })}
          {showPagination ? (
            <View style={styles.paginationRow}>
              <Pressable
                accessibilityRole="button"
                accessibilityLabel="上一页搜索结果"
                disabled={busy || loadingPage || !hasPrev}
                onPress={() => goToPage(pageIndex - 1)}
                style={[styles.pageButton, dark ? styles.inputDark : styles.inputLight, (!hasPrev || busy || loadingPage) ? styles.pageButtonDisabled : null]}
              >
                <Text style={[styles.pageButtonText, {color: hasPrev ? accent : secondary}]}>上一页</Text>
              </Pressable>
              <View style={styles.pageMeta}>
                {loadingPage ? (
                  <ActivityIndicator accessibilityLabel="正在切换搜索结果页" color={accent} size="small" />
                ) : (
                  <Text style={[styles.caption, {color: secondary}]}>
                    第 {pageIndex + 1}{totalPages !== null ? ` / ${totalPages}` : ''} 页{total !== null ? ` · 共 ${total} 条` : ''}
                  </Text>
                )}
              </View>
              <Pressable
                accessibilityRole="button"
                accessibilityLabel="下一页搜索结果"
                disabled={busy || loadingPage || !hasNext}
                onPress={() => goToPage(pageIndex + 1)}
                style={[styles.pageButton, dark ? styles.inputDark : styles.inputLight, (!hasNext || busy || loadingPage) ? styles.pageButtonDisabled : null]}
              >
                <Text style={[styles.pageButtonText, {color: hasNext ? accent : secondary}]}>下一页</Text>
              </Pressable>
            </View>
          ) : searched && currentResults.length > 0 ? (
            <Text style={[styles.caption, {color: secondary}]}>
              共 {total ?? currentResults.length} 条结果
            </Text>
          ) : null}
          {searched && !busy && !loadingPage && !error && currentResults.length === 0 ? <Text style={[styles.copy, {color: secondary}]}>没有找到候选，可以调整片名或直接输入 Bangumi ID。</Text> : null}
          <Pressable accessibilityRole="button" accessibilityLabel="取消关联 / 忽略自动匹配" disabled={busy || loadingPage} onPress={ignore} style={[styles.ignore, dark ? styles.inputDark : styles.inputLight]}><Text style={[styles.copyStrong, {color: foreground}]}>取消关联 / 忽略自动匹配</Text></Pressable>
        </ScrollView>
        {toast ? (
          <View pointerEvents="none" style={[styles.toastPosition, {bottom: Math.max(insets.bottom, 16) + 8}]}>
            <View
              testID="metadata-action-toast"
              accessible
              accessibilityLabel={`${toast.title}。${toast.detail}`}
              accessibilityLiveRegion="polite"
              style={[styles.toastCard, dark ? styles.toastCardDark : styles.toastCardLight]}
            >
              <OrvexGlassSurface style={StyleSheet.absoluteFill} />
              <View style={[styles.toastIcon, {backgroundColor: accent}]}>
                <Text style={styles.toastIconText}>✓</Text>
              </View>
              <View style={styles.toastCopy}>
                <Text numberOfLines={1} style={[styles.toastTitle, {color: foreground}]}>{toast.title}</Text>
                <Text numberOfLines={2} style={[styles.toastDetail, {color: secondary}]}>{toast.detail}</Text>
              </View>
            </View>
          </View>
        ) : null}
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  root: {flex: 1}, rootDark: {backgroundColor: orvexDarkPalette.canvas}, rootLight: {backgroundColor: orvexLightPalette.canvas},
  content: {paddingHorizontal: 20, paddingTop: 12, paddingBottom: 24, gap: 10}, scope: {...orvexType.callout, fontWeight: '700'}, section: {...orvexType.subhead, fontWeight: '600'},
  copy: {...orvexType.footnote, lineHeight: 20}, caption: {...orvexType.caption, lineHeight: 17}, copyStrong: {...orvexType.subhead, lineHeight: 20, fontWeight: '600'}, card: {padding: 12, borderRadius: orvexRadius.m, gap: 4},
  searchGroup: {gap: 8}, searchRow: {flexDirection: 'row', gap: 8, alignItems: 'center'}, input: {flex: 1, minHeight: 42, borderWidth: StyleSheet.hairlineWidth, borderRadius: orvexRadius.s, paddingHorizontal: 12, ...orvexType.subhead}, inputDark: {borderColor: orvexDarkPalette.separator}, inputLight: {borderColor: orvexLightPalette.separator},
  searchButton: {minWidth: 64, minHeight: 42, borderRadius: orvexRadius.s, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 12}, searchButtonText: {color: orvexDarkPalette.onMedia, fontWeight: '600'},
  secondarySearchButton: {borderWidth: StyleSheet.hairlineWidth, backgroundColor: orvexLightPalette.fillSecondary}, secondarySearchButtonText: {fontWeight: '600'},
  spinner: {paddingVertical: 10}, error: {...orvexType.footnote, lineHeight: 20}, errorDark: {color: orvexDarkPalette.danger}, errorLight: {color: orvexLightPalette.danger}, candidate: {flexDirection: 'row', gap: 10, padding: 8, borderWidth: StyleSheet.hairlineWidth, borderRadius: orvexRadius.m, alignItems: 'center'}, candidateMatched: {borderWidth: 1.5}, candidateDark: {borderColor: orvexDarkPalette.separator, backgroundColor: orvexDarkPalette.surface}, candidateLight: {borderColor: orvexLightPalette.separator, backgroundColor: orvexLightPalette.surface},
  matchedBadge: {height: 24, borderRadius: orvexRadius.s, paddingHorizontal: 8, alignItems: 'center', justifyContent: 'center'}, matchedBadgeText: {color: orvexDarkPalette.onMedia, ...orvexType.caption, fontWeight: '700'},
  posterFrame: {width: 52, height: 72, borderRadius: orvexRadius.xs}, posterImage: {width: 52, height: 72, borderRadius: orvexRadius.xs}, placeholder: {alignItems: 'center', justifyContent: 'center'}, placeholderDark: {backgroundColor: orvexDarkPalette.artworkPlaceholder}, placeholderLight: {backgroundColor: orvexLightPalette.artworkPlaceholder}, candidateCopy: {flex: 1, gap: 2}, retry: {minHeight: 36, alignItems: 'flex-start', justifyContent: 'center'},
  paginationRow: {flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between', gap: 8}, pageButton: {minWidth: 74, minHeight: 38, paddingHorizontal: 12, borderWidth: StyleSheet.hairlineWidth, borderRadius: orvexRadius.s, alignItems: 'center', justifyContent: 'center'}, pageButtonDisabled: {opacity: 0.45}, pageButtonText: {...orvexType.footnote, fontWeight: '600'}, pageMeta: {flex: 1, alignItems: 'center', justifyContent: 'center'},
  ignore: {minHeight: 44, borderWidth: StyleSheet.hairlineWidth, borderRadius: orvexRadius.s, alignItems: 'center', justifyContent: 'center', marginTop: 4},
  toastPosition: {position: 'absolute', left: 20, right: 20, zIndex: 20, alignItems: 'center'},
  toastCard: {maxWidth: 380, width: '100%', flexDirection: 'row', alignItems: 'center', gap: 10, overflow: 'hidden', borderRadius: orvexRadius.l, borderWidth: StyleSheet.hairlineWidth, paddingHorizontal: 14, paddingVertical: 11, shadowColor: orvexLightPalette.label, shadowOpacity: 0.18, shadowRadius: 12, shadowOffset: {width: 0, height: 6}},
  toastCardDark: {borderColor: orvexDarkPalette.separator, backgroundColor: orvexDarkPalette.surfaceElevated},
  toastCardLight: {borderColor: orvexLightPalette.separator, backgroundColor: orvexLightPalette.surfaceElevated},
  toastIcon: {width: 24, height: 24, borderRadius: orvexRadius.s, alignItems: 'center', justifyContent: 'center'},
  toastIconText: {color: orvexDarkPalette.onMedia, ...orvexType.footnote, fontWeight: '700'},
  toastCopy: {flex: 1, gap: 2},
  toastTitle: {...orvexType.footnote, fontWeight: '700'},
  toastDetail: {...orvexType.caption, lineHeight: 16},
});
