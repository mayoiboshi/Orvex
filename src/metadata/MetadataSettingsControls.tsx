import React from 'react';
import {Pressable, StyleSheet, Switch, Text, View} from 'react-native';
import type {MetadataControllerSnapshot} from './metadataController';

export function MetadataSettingsControls({snapshot, ready, initializationError, providerSummary, dark, foreground, secondary, accent, onAutomaticChange, onRetry, onRetryInitialization, onOpenProviderSettings}: {
  snapshot: MetadataControllerSnapshot;
  ready: boolean;
  initializationError: string;
  providerSummary?: string;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  onAutomaticChange: (enabled: boolean) => void;
  onRetry: () => void;
  onRetryInitialization: () => void;
  onOpenProviderSettings?: () => void;
}) {
  const records = Object.values(snapshot.state.records);
  const retryCount = records.filter(record => record.status === 'failed' || record.status === 'notFound').length;
  const status = !ready ? '正在读取本地状态…'
    : snapshot.processingMediaId ? '正在查询整理后的片名…'
      : snapshot.queueCount > 0 ? `队列中 ${snapshot.queueCount} 项`
        : records.length > 0 ? `已记录 ${records.length} 个视频的匹配状态` : '尚无匹配记录';
  return <>
    <View style={styles.row}>
      <View style={styles.copy}>
        <Text style={[styles.label, {color: foreground}]}>自动匹配番剧</Text>
        <Text style={[styles.detail, {color: secondary}]}>{status}</Text>
      </View>
      <Switch accessibilityLabel="自动匹配番剧" disabled={!ready} value={snapshot.state.automatic} onValueChange={onAutomaticChange} trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}} />
    </View>
    {!ready && initializationError ? <>
      <Text accessibilityRole="alert" style={[styles.error, dark ? styles.errorDark : styles.errorLight]}>{initializationError}</Text>
      <Pressable accessibilityRole="button" accessibilityLabel="重试读取本地番剧资料" onPress={onRetryInitialization} style={styles.retry}><Text style={[styles.retryText, {color: accent}]}>重试读取本地资料</Text><Text style={[styles.chevron, {color: secondary}]}>›</Text></Pressable>
    </> : null}
    {snapshot.storageWarning || snapshot.actionError ? <Text accessibilityRole="alert" style={[styles.error, dark ? styles.errorDark : styles.errorLight]}>{snapshot.actionError ?? snapshot.storageWarning}</Text> : null}
    {retryCount > 0 ? <Pressable accessibilityRole="button" accessibilityLabel={`重试 ${retryCount} 项番剧匹配`} disabled={!ready} onPress={onRetry} style={styles.retry}><Text style={[styles.retryText, {color: accent}]}>重试失败或未找到（{retryCount}）</Text><Text style={[styles.chevron, {color: secondary}]}>›</Text></Pressable> : null}
    {onOpenProviderSettings ? <Pressable accessibilityRole="button" accessibilityLabel="配置 TMDB 与多平台评分数据源" onPress={onOpenProviderSettings} style={styles.retry}><Text style={[styles.retryText, {color: foreground}]}>TMDB 与多平台评分</Text><Text style={[styles.chevron, {color: secondary}]}>{providerSummary ?? '未配置'} ›</Text></Pressable> : null}
    <Text style={[styles.note, {color: secondary}]}>仅查询整理后的片名；不会上传视频、字幕或文件路径。匹配状态与查询缓存保存在本机，可在媒体库中查看和更正。</Text>
  </>;
}

const styles = StyleSheet.create({
  row: {minHeight: 66, paddingHorizontal: 16, paddingVertical: 10, flexDirection: 'row', alignItems: 'center', gap: 16},
  copy: {flex: 1}, label: {fontSize: 16, fontWeight: '600'}, detail: {fontSize: 13, lineHeight: 18, marginTop: 3},
  error: {fontSize: 13, lineHeight: 18, paddingHorizontal: 16, paddingBottom: 10}, errorDark: {color: '#FFB4AB'}, errorLight: {color: '#B42318'},
  retry: {minHeight: 48, paddingHorizontal: 16, flexDirection: 'row', alignItems: 'center', justifyContent: 'space-between'},
  retryText: {fontSize: 15, fontWeight: '600'}, chevron: {fontSize: 18}, note: {fontSize: 13, lineHeight: 19, paddingHorizontal: 16, paddingBottom: 12},
});
