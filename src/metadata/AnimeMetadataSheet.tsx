import React, {useEffect, useRef, useState} from 'react';
import {orvexDarkPalette, orvexLightPalette, orvexRadius} from '../ui/designTokens';
import {
  ActivityIndicator,
  Image,
  Modal,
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
  const [results, setResults] = useState<AnimeSubject[]>([]);
  const [total, setTotal] = useState<number | null>(null);
  const [nextOffset, setNextOffset] = useState(0);
  const [hasMore, setHasMore] = useState(false);
  const [searched, setSearched] = useState(false);
  const [busy, setBusy] = useState(false);
  const [loadingMore, setLoadingMore] = useState(false);
  const [error, setError] = useState('');
  const [notice, setNotice] = useState('');
  const [posterFailures, setPosterFailures] = useState<Record<number, boolean>>({});

  useEffect(() => {
    sheetEpoch.current += 1;
    if (!visible) return;
    request.current?.abort();
    request.current = null;
    setBusy(false);
    setLoadingMore(false);
    queryRevision.current += 1;
    setQuery(openContentRef.current.query);
    setResults(openContentRef.current.candidates);
    setTotal(null);
    setNextOffset(0);
    setHasMore(false);
    setSearched(false);
    setError('');
    setNotice('');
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
    setResults([]);
    setTotal(null);
    setNextOffset(0);
    setHasMore(false);
    setLoadingMore(false);
    setSearched(false);
    setError('');
  }

  async function search() {
    const title = query.trim();
    if (title.length < 2) { setError('请输入至少两个字符的作品标题。'); return; }
    const active = beginRequest();
    const revision = queryRevision.current;
    setBusy(true); setLoadingMore(false); setError(''); setNotice('');
    setSearched(true);
    try {
      const hasPagedSearch = typeof controller.searchSubjectsPage === 'function';
      const page = hasPagedSearch
        ? await controller.searchSubjectsPage(title, {limit: 20, offset: 0}, active.signal)
        : {total: null, limit: 20, offset: 0, data: await controller.searchSubjects(title, active.signal)};
      if (!active.signal.aborted && request.current === active && queryRevision.current === revision && query.trim() === title) {
        setResults(page.data);
        setTotal(page.total);
        setNextOffset(page.offset + page.data.length);
        setHasMore(
          hasPagedSearch &&
          page.data.length > 0 &&
          (page.total !== null ? page.offset + page.data.length < page.total : page.data.length >= page.limit),
        );
      }
    } catch (value) {
      if (!active.signal.aborted && request.current === active && queryRevision.current === revision) setError(value instanceof Error ? value.message : '搜索失败，请重试。');
    } finally {
      if (request.current === active) { request.current = null; setBusy(false); }
    }
  }

  async function loadMore() {
    const title = query.trim();
    if (title.length < 2 || busy || loadingMore || !hasMore || typeof controller.searchSubjectsPage !== 'function') return;
    const active = beginRequest();
    const revision = queryRevision.current;
    setLoadingMore(true); setError('');
    try {
      const page = await controller.searchSubjectsPage(title, {limit: 20, offset: nextOffset}, active.signal);
      if (!active.signal.aborted && request.current === active && queryRevision.current === revision && query.trim() === title) {
        setResults(current => {
          const seen = new Set(current.map(item => item.id));
          return [...current, ...page.data.filter(item => !seen.has(item.id))];
        });
        setTotal(page.total);
        setNextOffset(page.offset + page.data.length);
        setHasMore(
          page.data.length > 0 &&
          (page.total !== null ? page.offset + page.data.length < page.total : page.data.length >= page.limit),
        );
      }
    } catch (value) {
      if (!active.signal.aborted && request.current === active && queryRevision.current === revision) {
        setError(value instanceof Error ? value.message : '加载更多失败，请重试。');
      }
    } finally {
      if (request.current === active) { request.current = null; setLoadingMore(false); }
    }
  }

  async function choose(subject: AnimeSubject) {
    const epoch = sheetEpoch.current;
    const active = beginRequest();
    setBusy(true); setError(''); setNotice('');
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
    setNotice(result.preservedManualCount > 0
      ? `已关联 ${result.appliedCount} 个视频；${result.preservedManualCount} 个已有单独人工选择的视频保持原关联。`
      : `已将 ${result.appliedCount} 个视频关联到此作品。`);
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
      setNotice(result.preservedManualCount > 0
        ? `已取消 ${result.appliedCount} 个视频的关联；${result.preservedManualCount} 个已有单独人工选择的视频保持不变。`
        : `已取消 ${result.appliedCount} 个视频的作品关联。`);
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

  return (
    <Modal animationType="slide" presentationStyle="pageSheet" visible={visible} onRequestClose={onClose}>
      <View style={[styles.root, dark ? styles.rootDark : styles.rootLight, {paddingBottom: Math.max(insets.bottom, 12)}]}>
        <OrvexGlassSurface style={StyleSheet.absoluteFill} />
        <View style={[styles.header, {paddingTop: Math.max(insets.top, 12)}]}>
          <Text accessibilityRole="header" style={[styles.title, {color: foreground}]}>番剧资料</Text>
          <Pressable accessibilityRole="button" accessibilityLabel="关闭番剧资料" onPress={onClose} style={styles.done}>
            <Text style={[styles.doneText, {color: accent}]}>完成</Text>
          </Pressable>
        </View>
        <ScrollView contentContainerStyle={styles.content} keyboardShouldPersistTaps="handled">
          <Text style={[styles.scope, {color: foreground}]}>{label}</Text>
          {media.length > 1 ? <Text style={[styles.copy, {color: secondary}]}>确认或取消关联将作用于这个分组内的文件；已有单独人工选择的文件会保留原关联。</Text> : null}
          {media.length > 1 ? <Text style={[styles.copy, {color: secondary}]}>分组状态：{Object.entries(media.reduce<Record<string, number>>((counts, item) => {
            const status = records[item.id]?.status;
            if (status) counts[status] = (counts[status] ?? 0) + 1;
            return counts;
          }, {})).map(([status, count]) => `${statusText[status as AnimeMetadataRecord['status']]} ${count}`).join(' · ') || '暂无匹配记录'}</Text> : null}
          {existing ? (
            <View style={styles.card}>
              <Text style={[styles.copyStrong, {color: foreground}]}>{statusText[existing.status]}</Text>
              {existing.subject ? <Text style={[styles.copy, {color: secondary}]}>{existing.subject.nameCn || existing.subject.name} · Bangumi ID {existing.subject.id}</Text> : null}
              {existing.error ? <Text style={[styles.copy, {color: secondary}]}>{existing.error}</Text> : null}
              {existing.status === 'matched' ? <Text style={[styles.copy, {color: secondary}]}>匹配有误？搜索其他作品可更换关联。</Text> : null}
              {(existing.status === 'failed' || existing.status === 'notFound') && media.length === 1 ? <Pressable accessibilityRole="button" accessibilityLabel="重试此视频的自动匹配" onPress={retryCurrent} style={styles.retry}><Text style={[styles.copyStrong, {color: accent}]}>重试匹配</Text></Pressable> : null}
            </View>
          ) : null}
          <Text style={[styles.section, {color: foreground}]}>按整理后的标题搜索</Text>
          <View style={styles.searchRow}>
            <TextInput accessibilityLabel="Bangumi 作品标题" value={query} onChangeText={changeQuery} placeholder="中文名 / 原名 / 别名" placeholderTextColor={secondary} returnKeyType="search" onSubmitEditing={search} style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]} />
            <Pressable accessibilityRole="button" accessibilityLabel="搜索 Bangumi" disabled={busy} onPress={search} style={[styles.searchButton, {backgroundColor: accent}]}>
              <Text style={styles.searchButtonText}>搜索</Text>
            </Pressable>
          </View>
          <Text style={[styles.copy, {color: secondary}]}>仅查询整理后的片名，不上传视频、字幕或文件路径。</Text>
          {busy ? <ActivityIndicator accessibilityLabel="正在读取 Bangumi 资料" color={accent} style={styles.spinner} /> : null}
          {error ? <Text accessibilityRole="alert" style={[styles.error, dark ? styles.errorDark : styles.errorLight]}>{error}</Text> : null}
          {notice ? <Text style={[styles.copy, {color: secondary}]}>{notice}</Text> : null}
          {results.map(subject => {
            const posterUri = allowedBangumiPosterUrl(subject.posterUrl);
            return (
              <Pressable key={subject.id} accessibilityRole="button" accessibilityLabel={`选择 ${subject.nameCn || subject.name}`} disabled={busy} onPress={() => choose(subject)} style={[styles.candidate, dark ? styles.candidateDark : styles.candidateLight]}>
                {posterUri && !posterFailures[subject.id] ? <Image source={{uri: posterUri}} onError={() => setPosterFailures(current => ({...current, [subject.id]: true}))} style={styles.posterImage} /> : <View style={[styles.posterFrame, styles.placeholder, dark ? styles.placeholderDark : styles.placeholderLight]}><Text style={{color: secondary}}>无海报</Text></View>}
                <View style={styles.candidateCopy}>
                  <Text style={[styles.copyStrong, {color: foreground}]}>{subject.nameCn || subject.name}</Text>
                  {subject.nameCn && subject.nameCn !== subject.name ? <Text style={[styles.copy, {color: secondary}]}>{subject.name}</Text> : null}
                  <Text style={[styles.copy, {color: secondary}]}>{[subject.platform, subject.date, subject.totalEpisodes ? `${subject.totalEpisodes} 集` : '集数未知'].filter(Boolean).join(' · ')}</Text>
                  <Text style={[styles.copy, {color: secondary}]}>Bangumi · ID {subject.id}</Text>
                </View>
              </Pressable>
            );
          })}
          {searched && results.length > 0 ? (
            <Text style={[styles.copy, {color: secondary}]}>
              已显示 {results.length} 条{total !== null ? ` / 共 ${total} 条` : ''}
            </Text>
          ) : null}
          {hasMore ? (
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="加载更多搜索结果"
              disabled={busy || loadingMore}
              onPress={loadMore}
              style={[styles.loadMore, dark ? styles.inputDark : styles.inputLight]}
            >
              {loadingMore ? (
                <ActivityIndicator accessibilityLabel="正在加载更多搜索结果" color={accent} />
              ) : (
                <Text style={[styles.copyStrong, {color: accent}]}>加载更多</Text>
              )}
            </Pressable>
          ) : null}
          {searched && !busy && !loadingMore && !error && results.length === 0 ? <Text style={[styles.copy, {color: secondary}]}>没有找到候选，可以调整片名或输入 subject ID。</Text> : null}
          <Text style={[styles.section, {color: foreground}]}>手动输入 subject ID</Text>
          <View style={styles.searchRow}>
            <TextInput accessibilityLabel="Bangumi subject ID" value={manualId} onChangeText={setManualId} keyboardType="number-pad" placeholder="例如 12345" placeholderTextColor={secondary} style={[styles.input, {color: foreground}, dark ? styles.inputDark : styles.inputLight]} />
            <Pressable accessibilityRole="button" accessibilityLabel="读取 subject ID" disabled={busy} onPress={lookupManualId} style={[styles.searchButton, {backgroundColor: accent}]}><Text style={styles.searchButtonText}>读取</Text></Pressable>
          </View>
          <Pressable accessibilityRole="button" accessibilityLabel="取消关联 / 忽略自动匹配" disabled={busy} onPress={ignore} style={[styles.ignore, dark ? styles.inputDark : styles.inputLight]}><Text style={[styles.copyStrong, {color: foreground}]}>取消关联 / 忽略自动匹配</Text></Pressable>
        </ScrollView>
      </View>
    </Modal>
  );
}

const styles = StyleSheet.create({
  root: {flex: 1}, rootDark: {backgroundColor: orvexDarkPalette.canvas}, rootLight: {backgroundColor: orvexLightPalette.canvas}, header: {minHeight: 60, paddingHorizontal: 20, paddingBottom: 12, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between'},
  title: {fontSize: 20, fontWeight: '700'}, done: {minWidth: 56, minHeight: 44, alignItems: 'flex-end', justifyContent: 'center'}, doneText: {fontSize: 16, fontWeight: '600'},
  content: {paddingHorizontal: 20, paddingBottom: 24, gap: 12}, scope: {fontSize: 17, fontWeight: '700'}, section: {fontSize: 16, fontWeight: '600', marginTop: 12},
  copy: {fontSize: 14, lineHeight: 21}, copyStrong: {fontSize: 15, lineHeight: 21, fontWeight: '600'}, card: {padding: 14, borderRadius: orvexRadius.m, gap: 5, backgroundColor: 'rgba(128,140,160,0.10)'},
  searchRow: {flexDirection: 'row', gap: 8, alignItems: 'center'}, input: {flex: 1, minHeight: 46, borderWidth: StyleSheet.hairlineWidth, borderRadius: orvexRadius.s, paddingHorizontal: 12, fontSize: 16}, inputDark: {borderColor: orvexDarkPalette.separator}, inputLight: {borderColor: orvexLightPalette.separator},
  searchButton: {minWidth: 68, minHeight: 44, borderRadius: orvexRadius.s, alignItems: 'center', justifyContent: 'center', paddingHorizontal: 12}, searchButtonText: {color: '#FFFFFF', fontWeight: '600'},
  spinner: {paddingVertical: 12}, error: {fontSize: 14, lineHeight: 20}, errorDark: {color: orvexDarkPalette.danger}, errorLight: {color: orvexLightPalette.danger}, candidate: {flexDirection: 'row', gap: 12, padding: 10, borderWidth: StyleSheet.hairlineWidth, borderRadius: orvexRadius.m, alignItems: 'center'}, candidateDark: {borderColor: orvexDarkPalette.separator, backgroundColor: orvexDarkPalette.surface}, candidateLight: {borderColor: orvexLightPalette.separator, backgroundColor: orvexLightPalette.surface},
  posterFrame: {width: 66, height: 92, borderRadius: orvexRadius.xs}, posterImage: {width: 66, height: 92, borderRadius: orvexRadius.xs}, placeholder: {alignItems: 'center', justifyContent: 'center'}, placeholderDark: {backgroundColor: orvexDarkPalette.artworkPlaceholder}, placeholderLight: {backgroundColor: orvexLightPalette.artworkPlaceholder}, candidateCopy: {flex: 1, gap: 3}, retry: {minHeight: 40, alignItems: 'flex-start', justifyContent: 'center'}, loadMore: {minHeight: 44, borderWidth: StyleSheet.hairlineWidth, borderRadius: orvexRadius.s, alignItems: 'center', justifyContent: 'center'}, ignore: {minHeight: 48, borderWidth: StyleSheet.hairlineWidth, borderRadius: orvexRadius.s, alignItems: 'center', justifyContent: 'center', marginTop: 6},
});
