import React, {useMemo} from 'react';
import {StyleSheet} from 'react-native';
import NativeSettingsView from '../../specs/OrvexSettingsNativeComponent';
import type {Appearance} from './appearanceStore';
import type {MetadataControllerSnapshot} from '../metadata/metadataController';
import {PLAYBACK_RATES, resolvePlaybackEndMode, type PlaybackEndMode, type PlaybackRate, type ReopenBehavior, type VideoFit} from './playerPreferenceStore';
import {usePlayerPreferencesEditor} from './usePlayerPreferencesEditor';
import {
  AI_MIRROR_SOURCE_LABELS,
  AI_OUTPUT_MODE_LABELS,
  formatStorageBytes,
  type AISubtitleMirrorSource,
  type AISubtitleOutputMode,
} from '../subtitles/aiSubtitles';
import {useAISubtitleSettings} from './useAISubtitleSettings';

type RowOption = {id: string; title: string; selected?: boolean};
type Section = {title?: string; footer?: string; rows: Row[]};
type Row = {
  id: string;
  title: string;
  detail?: string;
  value?: string;
  icon?: string;
  kind?: 'toggle' | 'action' | 'info' | 'subpage';
  on?: boolean;
  disabled?: boolean;
  destructive?: boolean;
  options?: RowOption[];
  rows?: Row[];
  sections?: Section[];
  footer?: string;
  announcement?: string;
};
type Category = {id: string; title: string; group: string; icon?: string; rows?: Row[]; sections?: Section[]; footer?: string; announcement?: string};

function collectNodeRows(node: {rows?: Row[]; sections?: Section[]}): Row[] {
  return node.sections ? node.sections.flatMap(section => section.rows) : node.rows ?? [];
}

function findRowInList(rows: Row[], targetId: string): Row | undefined {
  for (const row of rows) {
    if (row.id === targetId) return row;
    const nested = findRowInList(collectNodeRows(row), targetId);
    if (nested) return nested;
  }
  return undefined;
}

function findRowById(categories: Category[], targetId: string): Row | undefined {
  for (const category of categories) {
    const found = findRowInList(collectNodeRows(category), targetId);
    if (found) return found;
  }
  return undefined;
}
export type NativeSettingsProps = {
  miniPlayerEnabled: boolean; miniPlayerReady: boolean; miniPlayerIssue: string; onMiniPlayerEnabledChange: (enabled: boolean) => void;
  dark: boolean; accent: string; appearance: Appearance; appearanceIssue: string;
  reduceTransparency: boolean; systemReduceTransparency: boolean; transparencyPreferenceIssue: string;
  showContinue: boolean; homePreferenceIssue: string;
  metadataSnapshot: MetadataControllerSnapshot; metadataReady: boolean; metadataInitError: string;
  metadataProviderSummary?: string; onOpenMetadataProviders?: () => void;
  danmakuSummary?: string; onOpenDanmakuSettings?: () => void;
  resetCatalogDisabled: boolean; resetCatalogMessage: string; licenseCount: number; bottomInset: number; detailBottomInset: number;
  onAppearanceChange: (value: Appearance) => void; onReduceTransparencyChange: (value: boolean) => void;
  onShowContinueChange: (value: boolean) => void; onReopenBehaviorChange: (value: ReopenBehavior) => void;
  onAutoNextChange: (value: boolean) => void; onTouchGesturesChange: (value: boolean) => void;
  onAutomaticMetadataChange: (value: boolean) => void; onRetryMetadataInitialization: () => void;
  onRetryMetadata: () => void; onResetCatalog: () => void; onLicense: () => void; onDetailChange: (depth: number) => void;
};
const appearanceLabels = {system: '跟随系统', light: '浅色', dark: '深色'};
const reopenLabels = {resume: '继续上次进度', ask: '每次询问', restart: '从头开始'};
const fitLabels: Record<VideoFit, string> = {full: '自动', stretch: '拉伸', fill: '填充'};
const endModeLabels: Record<PlaybackEndMode, string> = {
  pause: '播放完暂停',
  next: '播完自动下一集（列表不循环）',
  listLoop: '播完自动下一集（列表循环）',
  singleLoop: '单集循环',
};
function buildAIModelActionRow(
  model: {
    id: string;
    title: string;
    detail: string;
    approxSizeBytes: number;
    downloadedBytes: number;
    status: string;
    progress: number;
    error: string;
    selected: boolean;
  },
  rowPrefix: string,
  supported: boolean,
  isGenerating: boolean,
): Row {
  const isDownloading = model.status === 'downloading';
  const isDownloaded = model.status === 'downloaded';
  const builtIn = model.id === 'apple-system';
  const isResumable = !isDownloaded && !isDownloading && model.downloadedBytes > 0;
  const pct = Math.round(model.progress * 100);
  const value = isDownloading
    ? `${pct}%（点击暂停）`
    : isDownloaded
      ? builtIn
        ? (model.selected ? '内置免下载 · 当前默认' : '内置免下载 · 点击设为默认')
        : `${formatStorageBytes(model.downloadedBytes)}${model.selected ? ' · 当前默认' : ' · 点击设为默认'}`
      : isResumable
        ? `已暂停 ${pct}% · 点击继续（${formatStorageBytes(model.downloadedBytes)} / ${formatStorageBytes(model.approxSizeBytes)}）`
        : `点击下载（${formatStorageBytes(model.approxSizeBytes)}）`;
  return {
    id: `${rowPrefix}:${model.id}`,
    title: model.title,
    icon: isDownloaded ? (model.selected ? 'checkmark.circle.fill' : 'checkmark.circle') : isDownloading ? 'pause.circle' : isResumable ? 'play.circle' : 'arrow.down.circle',
    value,
    detail: model.error ? `${model.detail}\n${model.error}` : model.detail,
    kind: 'action',
    disabled: !supported || (isGenerating && !isDownloading),
  };
}
function buildAIModelDeleteSection(
  models: Array<{id: string; title: string; downloadedBytes: number; status: string}>,
  rowPrefix: string,
  supported: boolean,
  isGenerating: boolean,
): Section[] {
  const removable = models.filter(
    model => model.id !== 'apple-system' && (model.status === 'downloaded' || model.downloadedBytes > 0),
  );
  if (removable.length === 0) return [];
  return [
    {
      title: '删除模型（释放空间）',
      footer: '删除单个模型文件或未完成的断点缓存；可随时重新下载。',
      rows: removable.map(model => ({
        id: `${rowPrefix}:${model.id}`,
        title: `删除 ${model.title}`,
        icon: 'trash',
        value: model.downloadedBytes > 0 ? formatStorageBytes(model.downloadedBytes) : '断点缓存',
        kind: 'action' as const,
        destructive: true,
        disabled: !supported || isGenerating,
      })),
    },
  ];
}
export function NativeSettings(p: NativeSettingsProps) {
  const {preferences, ready, issue, update} = usePlayerPreferencesEditor();
  const endMode = resolvePlaybackEndMode(preferences);
  const ai = useAISubtitleSettings();
  const categories = useMemo<Category[]>(() => {
    const records = Object.values(p.metadataSnapshot.state.records);
    const retryCount = records.filter(record => record.status === 'failed' || record.status === 'notFound').length;
    const metadataStatus = !p.metadataReady ? '正在读取本地状态…' : p.metadataSnapshot.processingMediaId ? '正在查询整理后的片名…'
      : p.metadataSnapshot.queueCount > 0 ? `队列中 ${p.metadataSnapshot.queueCount} 项` : records.length ? `已记录 ${records.length} 个视频的匹配状态` : '尚无匹配记录';
    const downloadedAsrCount = ai.state.models.filter(model => model.status === 'downloaded').length;
    const downloadableTranslationModels = ai.state.translationModels.filter(model => model.id !== 'apple-system');
    const downloadedTranslationCount = downloadableTranslationModels.filter(model => model.status === 'downloaded').length;
    const translationSummaryValue = ai.state.selectedTranslationModelId === 'apple-system'
      ? `${ai.state.selectedTranslationModelTitle} · 内置免下载`
      : `${ai.state.selectedTranslationModelTitle} · 已下载 ${downloadedTranslationCount}/${downloadableTranslationModels.length}`;
    const aiAnnouncement = ai.actionIssue || ai.state.job.lastError || undefined;
    const aiStorageFooter = ai.actionIssue || (
      !ai.supported
        ? '当前运行环境暂不支持本地 AI 字幕引擎。'
        : ai.state.vadDownloaded
          ? '离线模型与 Silero VAD 语音检测组件已缓存在本机，不会参与 iCloud 备份。'
          : '模型与 Silero VAD 组件仅在首次下载后保存在本机，不会参与 iCloud 备份。'
    );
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
        {id: 'miniPlayer', title: '退出自动小窗', icon: 'pip', detail: p.miniPlayerIssue || '退出播放页收起到小条，退出应用时自动开启系统画中画；关闭后退出将停止播放。', kind: 'toggle', on: p.miniPlayerEnabled, disabled: !p.miniPlayerReady},
        {id: 'gestures', title: '触控手势', icon: 'hand.tap', detail: '两侧边缘双击前后 10 秒，中间双击播放/暂停；横滑定位、长按临时 2×，左右竖滑调节亮度与系统音量。', kind: 'toggle', on: preferences.touchGestures, disabled: !ready},
        {id: 'endMode', title: '播完后行为', icon: 'repeat', value: ready ? endModeLabels[endMode] : '读取中…', detail: '设置视频播放结束后的暂停、下一集连播或单集循环策略。', kind: 'action', disabled: !ready,
          options: (['pause', 'next', 'listLoop', 'singleLoop'] as const).map(value => ({id: value, title: endModeLabels[value], selected: endMode === value}))},
        {id: 'rate', title: '默认播放速度', icon: 'speedometer', value: ready ? `${preferences.rate}×` : '读取中…', kind: 'action', disabled: !ready,
          options: PLAYBACK_RATES.map(value => ({id: String(value), title: `${value}×`, selected: preferences.rate === value}))},
        {id: 'fit', title: '默认画面适配', icon: 'aspectratio', value: ready ? fitLabels[preferences.fit] : '读取中…', detail: preferences.fit === 'fill' ? '填充画面可能裁切边缘。' : preferences.fit === 'stretch' ? '拉伸至屏幕宽高比。' : '', kind: 'action', disabled: !ready,
          options: (['full', 'stretch', 'fill'] as const).map(value => ({id: value, title: fitLabels[value], selected: preferences.fit === value}))},
        {id: 'externalSubtitleInfo', title: '字幕能力', icon: 'captions.bubble', detail: '支持内置/本地/搜索/AI 双字幕、实时样式、自定义字体与 ±10s 同步。', value: '已接入', kind: 'info'},
        {id: 'danmakuSettings', title: '弹幕与屏蔽词设置', icon: 'bubble.left.and.bubble.right', value: p.danmakuSummary ?? '已开启', detail: '配置弹弹play弹幕源、繁简转换、默认显示区域及关键词/正则屏蔽词库。', kind: 'action'},
      ], announcement: issue, footer: issue || undefined},
      {id: 'home', title: '首页', group: '使用偏好', icon: 'sparkles', rows: [
        {id: 'continue', title: '显示继续观看', icon: 'clock', detail: '在首页显示可续播的视频。', kind: 'toggle', on: p.showContinue},
      ], announcement: p.homePreferenceIssue, footer: p.homePreferenceIssue || '首页续播设置会在重启后恢复。'},
      {
        id: 'aiSubtitles',
        title: 'AI 字幕',
        group: '使用偏好',
        icon: 'waveform',
        sections: [
          {
            title: '识别与翻译',
            rows: [
              {
                id: 'aiSpeechSubpage',
                title: '语音识别与模型',
                icon: 'waveform',
                value: `${ai.state.selectedModelTitle} · 已下载 ${downloadedAsrCount}/${ai.state.models.length}`,
                detail: ai.state.job.isGenerating
                  ? (ai.state.job.statusMessage || '正在生成字幕…')
                  : '配置默认语音识别模型并管理 Whisper / Kotoba 离线模型',
                kind: 'subpage',
                announcement: aiAnnouncement,
                sections: [
                  {
                    title: '默认识别模型',
                    rows: [
                      {
                        id: 'aiModel',
                        title: '当前默认模型',
                        icon: 'cpu',
                        value: ai.state.selectedModelTitle,
                        detail: ai.state.job.isGenerating
                          ? (ai.state.job.statusMessage || '正在生成字幕…')
                          : '按需下载离线语音识别模型；看日漫推荐「日语番剧专精」。',
                        kind: 'action',
                        disabled: !ai.supported || ai.state.job.isGenerating,
                        options: ai.state.models.map(model => ({
                          id: model.id,
                          title: model.title,
                          selected: model.id === ai.state.selectedModelId,
                        })),
                      },
                    ],
                  },
                  {
                    title: '离线语音识别模型',
                    footer: '点击未下载模型开始离线下载，点击已下载模型可设为默认；看日语番剧优先推荐「日语番剧专精」。',
                    rows: ai.state.models.map(model => buildAIModelActionRow(model, 'aiModelAction', ai.supported, ai.state.job.isGenerating)),
                  },
                  ...buildAIModelDeleteSection(ai.state.models, 'aiModelDelete', ai.supported, ai.state.job.isGenerating),
                ],
              },
              {
                id: 'aiTranslationSubpage',
                title: '翻译引擎与模型',
                icon: 'text.bubble',
                value: translationSummaryValue,
                detail: '配置离线上下文翻译引擎并管理本地 LLM 模型下载',
                kind: 'subpage',
                announcement: aiAnnouncement,
                sections: [
                  {
                    title: '默认翻译引擎',
                    rows: [
                      {
                        id: 'aiTranslationModel',
                        title: '当前默认引擎',
                        icon: 'text.bubble',
                        value: ai.state.selectedTranslationModelTitle,
                        detail: '本地 LLM 结合前 3 句上下文与动漫口语风格离线翻译；也可切换为免下载的 Apple 系统离线翻译。',
                        kind: 'action',
                        disabled: !ai.supported || ai.state.job.isGenerating,
                        options: ai.state.translationModels.map(model => ({
                          id: model.id,
                          title: model.title,
                          selected: model.id === ai.state.selectedTranslationModelId,
                        })),
                      },
                    ],
                  },
                  {
                    title: '离线翻译模型',
                    footer: '推荐「混元翻译 1.8B」（约 1.13 GB）兼顾速度与上下文质量；追求更自然口语可选「通义千问 3B」（约 2.10 GB）。',
                    rows: ai.state.translationModels.map(model => buildAIModelActionRow(model, 'aiTranslationModelAction', ai.supported, ai.state.job.isGenerating)),
                  },
                  ...buildAIModelDeleteSection(ai.state.translationModels, 'aiTranslationModelDelete', ai.supported, ai.state.job.isGenerating),
                ],
              },
            ],
          },
          {
            title: '输出偏好',
            rows: [
              {
                id: 'aiOutputMode',
                title: '输出字幕格式',
                icon: 'captions.bubble',
                value: AI_OUTPUT_MODE_LABELS[ai.state.outputMode],
                detail: '双语对照或仅中文将通过所选离线翻译引擎处理非中文对话。',
                kind: 'action',
                disabled: !ai.supported || ai.state.job.isGenerating,
                options: (['bilingual', 'chinese', 'original'] as const).map(value => ({
                  id: value,
                  title: AI_OUTPUT_MODE_LABELS[value],
                  selected: ai.state.outputMode === value,
                })),
              },
            ],
          },
          {
            title: '通用与存储',
            footer: aiStorageFooter,
            rows: [
              {
                id: 'aiGeneralSubpage',
                title: '通用与存储',
                icon: 'externaldrive',
                value: `${AI_MIRROR_SOURCE_LABELS[ai.state.mirrorSource]} · ${ai.state.totalDownloadedBytes > 0 ? `已占用 ${formatStorageBytes(ai.state.totalDownloadedBytes)}` : '未占用空间'}`,
                detail: '切换模型下载源、查看语音检测组件与清理本机缓存',
                kind: 'subpage',
                announcement: aiAnnouncement,
                sections: [
                  {
                    title: '下载源',
                    rows: [
                      {
                        id: 'aiMirrorSource',
                        title: '模型下载源',
                        icon: 'globe',
                        value: AI_MIRROR_SOURCE_LABELS[ai.state.mirrorSource],
                        detail: '国内网络推荐 hf-mirror 镜像；需要时可切换为 HuggingFace 官方源。',
                        kind: 'action',
                        disabled: !ai.supported,
                        options: (['hf-mirror', 'huggingface'] as const).map(value => ({
                          id: value,
                          title: AI_MIRROR_SOURCE_LABELS[value],
                          selected: ai.state.mirrorSource === value,
                        })),
                      },
                    ],
                  },
                  {
                    title: '组件与存储空间',
                    footer: ai.actionIssue || (!ai.supported ? '当前运行环境暂不支持本地 AI 字幕引擎。' : '离线模型与 Silero VAD 语音检测组件保存在本机 Application Support 目录，不会参与 iCloud 备份。'),
                    rows: [
                      {
                        id: 'aiVadStatus',
                        title: 'Silero VAD 语音检测组件',
                        icon: 'waveform.path.ecg',
                        value: ai.state.vadDownloaded ? '已就绪（约 0.9 MB）' : '未下载（随首个语音模型自动获取）',
                        detail: '用于过滤动漫片头/片尾纯音乐与静音段幻觉。',
                        kind: 'info',
                      },
                      {
                        id: 'aiClearSubtitles',
                        title: '清空 AI 字幕缓存',
                        icon: 'trash',
                        value: ai.state.cachedSubtitleCount > 0 ? `${ai.state.cachedSubtitleCount} 集 · ${formatStorageBytes(ai.state.cachedSubtitleBytes)}` : '暂无缓存',
                        detail: '删除本机已生成并保存的所有剧集 AI 字幕文件（不会删除已下载的离线模型）。',
                        kind: 'action',
                        destructive: true,
                        disabled: !ai.supported || ai.state.job.isGenerating || ai.state.cachedSubtitleCount <= 0,
                      },
                      {
                        id: 'aiClearModels',
                        title: '清理已下载模型',
                        icon: 'trash',
                        value: ai.state.totalDownloadedBytes > 0 ? `已占用 ${formatStorageBytes(ai.state.totalDownloadedBytes)}` : '未占用空间',
                        detail: '删除本机已下载的语音识别模型、翻译 GGUF 模型与 Silero VAD 组件（可随时重新下载）。',
                        kind: 'action',
                        destructive: true,
                        disabled: !ai.supported || ai.state.job.isGenerating || ai.state.totalDownloadedBytes <= 0,
                      },
                    ],
                  },
                ],
              },
            ],
          },
        ],
        announcement: aiAnnouncement,
      },
      {id: 'records', title: '媒体记录', group: '媒体与资料', icon: 'trash', rows: [
        {id: 'reset', title: '清空媒体记录（保留视频）', icon: 'trash', detail: '仅清空列表、来源和播放历史；不备份，不删除视频。请先关闭播放器并等待扫描结束。', kind: 'action', destructive: true, disabled: p.resetCatalogDisabled},
      ], announcement: p.resetCatalogMessage, footer: p.resetCatalogMessage || undefined},
      {id: 'metadata', title: '资料匹配', group: '媒体与资料', icon: 'sparkles', rows: [
        {id: 'automatic', title: '自动匹配番剧', icon: 'sparkles', detail: metadataStatus, kind: 'toggle', on: p.metadataSnapshot.state.automatic, disabled: !p.metadataReady},
        {id: 'metadataProviders', title: 'TMDB 与多平台评分', icon: 'film', value: p.metadataProviderSummary ?? '未配置', detail: '配置 TMDB API Key、反代地址以及 MDBList / OMDb 多平台评分源。', kind: 'action'},
        ...(!p.metadataReady && p.metadataInitError ? [{id: 'metadataInit', title: '重试读取本地资料', icon: 'arrow.clockwise', detail: p.metadataInitError, kind: 'action' as const}] : []),
        ...(p.metadataSnapshot.storageWarning || p.metadataSnapshot.actionError ? [{id: 'metadataError', title: p.metadataSnapshot.actionError ?? p.metadataSnapshot.storageWarning!, icon: 'exclamationmark.triangle', kind: 'info' as const}] : []),
        ...(retryCount > 0 ? [{id: 'metadataRetry', title: `重试失败或未找到（${retryCount}）`, icon: 'arrow.clockwise', kind: 'action' as const, disabled: !p.metadataReady}] : []),
      ], announcement: p.metadataInitError || p.metadataSnapshot.actionError || p.metadataSnapshot.storageWarning || undefined, footer: '仅查询整理后的片名；不会上传视频、字幕或文件路径。匹配状态与查询缓存保存在本机，可在媒体库中查看和更正。'},
      {id: 'about', title: '关于', group: '应用', icon: 'info.circle', rows: [
        {id: 'version', title: 'Orvex', icon: 'info.circle', detail: '版本 1.0.0 · React Native 0.88.1 · VLCKit 4.x', kind: 'info'},
        {id: 'license', title: '开源许可', icon: 'doc.text', detail: `查看随应用分发的第三方依赖许可（${p.licenseCount} 项）`, kind: 'action'},
      ]},
    ];
  }, [
    issue,
    p.appearance,
    p.appearanceIssue,
    p.danmakuSummary,
    p.homePreferenceIssue,
    p.licenseCount,
    p.metadataInitError,
    p.metadataProviderSummary,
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
    endMode,
    preferences.fit,
    preferences.rate,
    preferences.reopen,
    preferences.touchGestures,
    ready,
    ai.actionIssue,
    ai.state,
    ai.supported,
  ]);
  const modelJson = useMemo(() => JSON.stringify(categories), [categories]);
  const actions: Record<string, () => void> = {
    reset: p.onResetCatalog, license: p.onLicense, metadataInit: p.onRetryMetadataInitialization, metadataRetry: p.onRetryMetadata,
    metadataProviders: () => p.onOpenMetadataProviders?.(),
    danmakuSettings: () => p.onOpenDanmakuSettings?.(),
    ...Object.fromEntries(ai.state.models.map(model => [`aiModelAction:${model.id}`, () => { ai.toggleDownloadModel(model.id).catch(() => {}); }])),
    ...Object.fromEntries(ai.state.models.map(model => [`aiModelDelete:${model.id}`, () => { ai.deleteModel(model.id).catch(() => {}); }])),
    ...Object.fromEntries(ai.state.translationModels.map(model => [`aiTranslationModelAction:${model.id}`, () => { ai.toggleDownloadModel(model.id).catch(() => {}); }])),
    ...Object.fromEntries(
      ai.state.translationModels
        .filter(model => model.id !== 'apple-system')
        .map(model => [`aiTranslationModelDelete:${model.id}`, () => { ai.deleteModel(model.id).catch(() => {}); }]),
    ),
    aiClearSubtitles: () => { ai.clearCachedSubtitles().catch(() => {}); },
    aiClearModels: () => { ai.clearModels().catch(() => {}); },
  };
  const selects: Record<string, (optionId: string) => void> = {
    theme: optionId => {
      if (optionId === 'system' || optionId === 'light' || optionId === 'dark') p.onAppearanceChange(optionId);
    },
    reopen: optionId => {
      if (optionId === 'resume' || optionId === 'ask' || optionId === 'restart') {
        update({reopen: optionId});
        p.onReopenBehaviorChange(optionId);
      }
    },
    rate: optionId => {
      const rate = PLAYBACK_RATES.find(item => String(item) === optionId);
      if (rate !== undefined) update({rate: rate as PlaybackRate});
    },
    fit: optionId => {
      if (optionId === 'full' || optionId === 'stretch' || optionId === 'fill') update({fit: optionId as VideoFit});
    },
    endMode: optionId => {
      if (optionId === 'pause' || optionId === 'next' || optionId === 'listLoop' || optionId === 'singleLoop') {
        const nextAutoNext = optionId === 'next' || optionId === 'listLoop';
        update({endMode: optionId as PlaybackEndMode, autoNext: nextAutoNext});
        p.onAutoNextChange(nextAutoNext);
      }
    },
    aiModel: optionId => {
      ai.selectModel(optionId).catch(() => {});
    },
    aiTranslationModel: optionId => {
      ai.selectTranslationModel(optionId).catch(() => {});
    },
    aiOutputMode: optionId => {
      if (optionId === 'bilingual' || optionId === 'chinese' || optionId === 'original') {
        ai.selectOutputMode(optionId as AISubtitleOutputMode).catch(() => {});
      }
    },
    aiMirrorSource: optionId => {
      if (optionId === 'hf-mirror' || optionId === 'huggingface') {
        ai.selectMirrorSource(optionId as AISubtitleMirrorSource).catch(() => {});
      }
    },
  };
  const toggles: Record<string, (value: boolean) => void> = {
    miniPlayer: p.onMiniPlayerEnabledChange,
    transparency: p.onReduceTransparencyChange, continue: p.onShowContinueChange, automatic: p.onAutomaticMetadataChange,
    gestures: value => {update({touchGestures: value}); p.onTouchGesturesChange(value);},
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
        const row = findRowById(categories, rowId);
        if (!row || row.disabled || !row.options?.some(option => option.id === optionId)) return;
        selects[rowId]?.(optionId);
        return;
      }
      const row = findRowById(categories, e.id);
      if (!row || row.disabled) return;
      if (e.type === 'action' && row.kind === 'action' && !row.options?.length) actions[e.id]?.();
      if (e.type === 'toggle' && row.kind === 'toggle' && typeof e.value === 'boolean') toggles[e.id]?.(e.value);
    }} />;
}
const styles = StyleSheet.create({fill: {flex: 1}});
