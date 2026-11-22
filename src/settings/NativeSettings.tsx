import React, {useMemo} from 'react';
import {StyleSheet} from 'react-native';
import NativeSettingsView from '../../specs/OrvexSettingsNativeComponent';
import type {Appearance} from './appearanceStore';
import type {MetadataControllerSnapshot} from '../metadata/metadataController';
import {PLAYBACK_RATES, type PlaybackRate, type ReopenBehavior, type VideoFit} from './playerPreferenceStore';
import {usePlayerPreferencesEditor} from './usePlayerPreferencesEditor';

type RowOption = {id: string; title: string; selected?: boolean};
type Row = {id: string; title: string; detail?: string; value?: string; icon?: string; kind?: 'toggle' | 'action' | 'info'; on?: boolean; disabled?: boolean; destructive?: boolean; options?: RowOption[]};
type Category = {id: string; title: string; group: string; icon?: string; rows: Row[]; footer?: string; announcement?: string};
export type NativeSettingsProps = {
  miniPlayerEnabled: boolean; miniPlayerReady: boolean; miniPlayerIssue: string; onMiniPlayerEnabledChange: (enabled: boolean) => void;
  dark: boolean; accent: string; appearance: Appearance; appearanceIssue: string;
  reduceTransparency: boolean; systemReduceTransparency: boolean; transparencyPreferenceIssue: string;
  showContinue: boolean; homePreferenceIssue: string;
  metadataSnapshot: MetadataControllerSnapshot; metadataReady: boolean; metadataInitError: string;
  resetCatalogDisabled: boolean; resetCatalogMessage: string; licenseCount: number; bottomInset: number; detailBottomInset: number;
  onAppearanceChange: (value: Appearance) => void; onReduceTransparencyChange: (value: boolean) => void;
  onShowContinueChange: (value: boolean) => void; onReopenBehaviorChange: (value: ReopenBehavior) => void;
  onAutoNextChange: (value: boolean) => void; onTouchGesturesChange: (value: boolean) => void;
  onAutomaticMetadataChange: (value: boolean) => void; onRetryMetadataInitialization: () => void;
  onRetryMetadata: () => void; onResetCatalog: () => void; onLicense: () => void; onDetailChange: (depth: number) => void;
};
const appearanceLabels = {system: '跟随系统', light: '浅色', dark: '深色'};
const reopenLabels = {resume: '继续上次进度', ask: '每次询问', restart: '从头开始'};
export function NativeSettings(p: NativeSettingsProps) {
  const {preferences, ready, issue, update} = usePlayerPreferencesEditor();
  const categories = useMemo<Category[]>(() => {
    const records = Object.values(p.metadataSnapshot.state.records);
    const retryCount = records.filter(record => record.status === 'failed' || record.status === 'notFound').length;
    const metadataStatus = !p.metadataReady ? '正在读取本地状态…' : p.metadataSnapshot.processingMediaId ? '正在查询整理后的片名…'
      : p.metadataSnapshot.queueCount > 0 ? `队列中 ${p.metadataSnapshot.queueCount} 项` : records.length ? `已记录 ${records.length} 个视频的匹配状态` : '尚无匹配记录';
    return [
      {id: 'appearance', title: '外观', group: '使用偏好', icon: 'circle.lefthalf.filled', rows: [
        {id: 'theme', title: '主题', icon: 'paintbrush', value: appearanceLabels[p.appearance], kind: 'action',
          options: (['system', 'light', 'dark'] as const).map(value => ({id: value, title: appearanceLabels[value], selected: p.appearance === value}))},
        {id: 'transparency', title: '减少透明效果', icon: 'eye', kind: 'toggle', on: p.reduceTransparency,
          detail: p.transparencyPreferenceIssue || (p.systemReduceTransparency ? 'iOS 已启用此辅助功能，玻璃表面将改用不透明背景。' : '使用不透明背景替代系统玻璃表面。')},
      ], announcement: p.appearanceIssue || p.transparencyPreferenceIssue, footer: p.appearanceIssue || '外观偏好保存在本机。'},
      {id: 'playback', title: '播放', group: '使用偏好', icon: 'play.circle', rows: [
        {id: 'reopen', title: '重新打开视频', icon: 'arrow.counterclockwise', value: ready ? reopenLabels[preferences.reopen ?? 'resume'] : '读取中…', detail: '再次打开时决定是否恢复上次进度。', kind: 'action', disabled: !ready,
          options: (['resume', 'ask', 'restart'] as const).map(value => ({id: value, title: reopenLabels[value], selected: (preferences.reopen ?? 'resume') === value}))},
        {id: 'miniPlayer', title: '迷你播放器', icon: 'pip', detail: p.miniPlayerIssue || '退出播放页后暂停并收起到小条；关闭后退出会停止播放。', kind: 'toggle', on: p.miniPlayerEnabled, disabled: !p.miniPlayerReady},
        {id: 'gestures', title: '触控手势', icon: 'hand.tap', detail: '两侧边缘双击前后 10 秒，中间双击播放/暂停；横滑定位、长按临时 2×，左右竖滑调节亮度与系统音量。', kind: 'toggle', on: preferences.touchGestures, disabled: !ready},
        {id: 'autoNext', title: '自动播放下一集', icon: 'forward.end', detail: '仅在同一确认作品中下一集集号连续且唯一时自动推进。', kind: 'toggle', on: preferences.autoNext, disabled: !ready},
        {id: 'rate', title: '默认播放速度', icon: 'speedometer', value: ready ? `${preferences.rate}×` : '读取中…', kind: 'action', disabled: !ready,
          options: PLAYBACK_RATES.map(value => ({id: String(value), title: `${value}×`, selected: preferences.rate === value}))},
        {id: 'fit', title: '默认画面适配', icon: 'aspectratio', value: ready ? preferences.fit === 'fill' ? '填满画面' : '完整显示' : '读取中…', detail: preferences.fit === 'fill' ? '填满画面可能裁切边缘。' : '', kind: 'action', disabled: !ready,
          options: [{id: 'full', title: '完整显示', selected: preferences.fit === 'full'}, {id: 'fill', title: '填满画面', selected: preferences.fit === 'fill'}]},
        {id: 'externalSubtitleInfo', title: '外挂字幕', icon: 'captions.bubble', detail: '播放页可选择外置字幕；样式与同步设置尚未迁移。', value: '部分接入', kind: 'info'},
      ], announcement: issue, footer: issue || undefined},
      {id: 'home', title: '首页', group: '使用偏好', icon: 'sparkles', rows: [
        {id: 'continue', title: '显示继续观看', icon: 'clock', detail: '在首页显示可续播的视频。', kind: 'toggle', on: p.showContinue},
      ], announcement: p.homePreferenceIssue, footer: p.homePreferenceIssue || '首页续播设置会在重启后恢复。'},
      {id: 'records', title: '媒体记录', group: '媒体与资料', icon: 'trash', rows: [
        {id: 'reset', title: '清空媒体记录（保留视频）', icon: 'trash', detail: '仅清空列表、来源和播放历史；不备份，不删除视频。请先关闭播放器并等待扫描结束。', kind: 'action', destructive: true, disabled: p.resetCatalogDisabled},
      ], announcement: p.resetCatalogMessage, footer: p.resetCatalogMessage || undefined},
      {id: 'metadata', title: '资料匹配', group: '媒体与资料', icon: 'sparkles', rows: [
        {id: 'automatic', title: '自动匹配番剧', icon: 'sparkles', detail: metadataStatus, kind: 'toggle', on: p.metadataSnapshot.state.automatic, disabled: !p.metadataReady},
        ...(!p.metadataReady && p.metadataInitError ? [{id: 'metadataInit', title: '重试读取本地资料', icon: 'arrow.clockwise', detail: p.metadataInitError, kind: 'action' as const}] : []),
        ...(p.metadataSnapshot.storageWarning || p.metadataSnapshot.actionError ? [{id: 'metadataError', title: p.metadataSnapshot.actionError ?? p.metadataSnapshot.storageWarning!, icon: 'exclamationmark.triangle', kind: 'info' as const}] : []),
        ...(retryCount > 0 ? [{id: 'metadataRetry', title: `重试失败或未找到（${retryCount}）`, icon: 'arrow.clockwise', kind: 'action' as const, disabled: !p.metadataReady}] : []),
      ], announcement: p.metadataInitError || p.metadataSnapshot.actionError || p.metadataSnapshot.storageWarning || undefined, footer: '仅查询整理后的片名；不会上传视频、字幕或文件路径。匹配状态与查询缓存保存在本机，可在媒体库中查看和更正。'},
      {id: 'about', title: '关于', group: '应用', icon: 'info.circle', rows: [
        {id: 'version', title: 'Orvex RN', icon: 'info.circle', detail: '版本 1.0 · React Native 0.88.1 · MobileVLCKit 3.7.5', kind: 'info'},
        {id: 'license', title: '开源许可', icon: 'doc.text', detail: `查看随应用分发的第三方依赖许可（${p.licenseCount} 项）`, kind: 'action'},
      ]},
    ];
  }, [
    issue,
    p.appearance,
    p.appearanceIssue,
    p.homePreferenceIssue,
    p.licenseCount,
    p.metadataInitError,
    p.metadataReady,
    p.metadataSnapshot,
    p.miniPlayerEnabled,
    p.miniPlayerIssue,
    p.miniPlayerReady,
    p.reduceTransparency,
    p.resetCatalogDisabled,
    p.resetCatalogMessage,
    p.showContinue,
    p.systemReduceTransparency,
    p.transparencyPreferenceIssue,
    preferences.autoNext,
    preferences.fit,
    preferences.rate,
    preferences.reopen,
    preferences.touchGestures,
    ready,
  ]);
  const modelJson = useMemo(() => JSON.stringify(categories), [categories]);
  const actions: Record<string, () => void> = {
    reset: p.onResetCatalog, license: p.onLicense, metadataInit: p.onRetryMetadataInitialization, metadataRetry: p.onRetryMetadata,
  };
  const selects: Record<string, (optionId: string) => void> = {
    theme: optionId => {
      if (optionId === 'system' || optionId === 'light' || optionId === 'dark') p.onAppearanceChange(optionId);
    },
    reopen: optionId => {
      if (optionId === 'resume' || optionId === 'ask' || optionId === 'restart') {
        p.onReopenBehaviorChange(optionId);
        update({reopen: optionId});
      }
    },
    rate: optionId => {
      const rate = PLAYBACK_RATES.find(item => String(item) === optionId);
      if (rate !== undefined) update({rate: rate as PlaybackRate});
    },
    fit: optionId => {
      if (optionId === 'full' || optionId === 'fill') update({fit: optionId as VideoFit});
    },
  };
  const toggles: Record<string, (value: boolean) => void> = {
    miniPlayer: p.onMiniPlayerEnabledChange,
    transparency: p.onReduceTransparencyChange, continue: p.onShowContinueChange, automatic: p.onAutomaticMetadataChange,
    gestures: value => {p.onTouchGesturesChange(value); update({touchGestures: value});},
    autoNext: value => {p.onAutoNextChange(value); update({autoNext: value});},
  };
  return <NativeSettingsView testID="native-settings" style={styles.fill} modelJson={modelJson} dark={p.dark}
    reduceTransparency={p.reduceTransparency || p.systemReduceTransparency} bottomInset={p.bottomInset} detailBottomInset={p.detailBottomInset}
    onSettingsEvent={event => {
      const e = event.nativeEvent;
      if (e.type === 'navigation' && (e.depth === 0 || e.depth === 1)) {p.onDetailChange(e.depth); return;}
      if (e.type === 'select') {
        const sep = e.id.indexOf(':');
        if (sep <= 0) return;
        const rowId = e.id.slice(0, sep);
        const optionId = e.id.slice(sep + 1);
        const row = categories.flatMap(category => category.rows).find(item => item.id === rowId);
        if (!row || row.disabled || !row.options?.some(option => option.id === optionId)) return;
        selects[rowId]?.(optionId);
        return;
      }
      const row = categories.flatMap(category => category.rows).find(item => item.id === e.id);
      if (!row || row.disabled) return;
      if (e.type === 'action' && row.kind === 'action' && !row.options?.length) actions[e.id]?.();
      if (e.type === 'toggle' && row.kind === 'toggle' && typeof e.value === 'boolean') toggles[e.id]?.(e.value);
    }} />;
}
const styles = StyleSheet.create({fill: {flex: 1}});
