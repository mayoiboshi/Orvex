import React, {useState} from 'react';
import {
  Modal,
  Pressable,
  ScrollView,
  StyleSheet,
  Switch,
  Text,
  View,
} from 'react-native';

import openSourceLicenses from '../about/openSourceLicenses.json';
import type {MetadataControllerSnapshot} from '../metadata/metadataController';
import {MetadataSettingsControls} from '../metadata/MetadataSettingsControls';
import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import type {Appearance} from '../settings/appearanceStore';
import {NativeSettings} from '../settings/NativeSettings';
import {
  PLAYBACK_RATES,
  resolvePlaybackEndMode,
  type PlaybackEndMode,
  type PlaybackRate,
  type ReopenBehavior,
  type VideoFit,
} from '../settings/playerPreferenceStore';
import {usePlayerPreferencesEditor} from '../settings/usePlayerPreferencesEditor';
import {orvexType} from '../ui/designTokens';
import {styles} from '../ui/styles';
import {SettingsOptionMenu} from '../ui/SettingsOptionMenu';
import {GroupedListV2, GroupedRowDivider, GroupedRowIcon} from '../ui/V2Chrome';

type OpenSourceLicenseEntry = {
  name: string;
  version?: string | null;
  license?: string | null;
  licenseFiles?: Array<{filename: string; text: string}>;
  source?: string;
  text?: string;
};

export function SettingsPage({
  nativeSettings = false,
  onDetailChange,
  bottomInset = 0,
  detailBottomInset = 0,
  dark,
  foreground,
  secondary,
  accent,
  appearance,
  onAppearanceChange,
  appearanceIssue,
  reduceTransparency,
  systemReduceTransparency,
  transparencyPreferenceIssue,
  onReduceTransparencyChange,
  showContinue,
  onShowContinueChange,
  onReopenBehaviorChange,
  onAutoNextChange,
  onTouchGesturesChange,
  miniPlayerEnabled,
  miniPlayerReady,
  miniPlayerIssue,
  onMiniPlayerEnabledChange,
  homePreferenceIssue,
  metadataSnapshot,
  metadataReady,
  metadataInitError,
  metadataProviderSummary,
  onOpenMetadataProviders,
  danmakuSummary,
  onOpenDanmakuSettings,
  onRetryMetadataInitialization,
  onAutomaticMetadataChange,
  onRetryMetadata,
  onResetCatalog,
  resetCatalogDisabled,
  resetCatalogMessage,
}: {
  nativeSettings?: boolean;
  onDetailChange: (depth: number) => void;
  bottomInset?: number;
  detailBottomInset?: number;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  appearance: Appearance;
  onAppearanceChange: (appearance: Appearance) => void;
  appearanceIssue: string;
  reduceTransparency: boolean;
  systemReduceTransparency: boolean;
  transparencyPreferenceIssue: string;
  onReduceTransparencyChange: (reduceTransparency: boolean) => void;
  showContinue: boolean;
  onShowContinueChange: (showContinue: boolean) => void;
  onReopenBehaviorChange: (behavior: ReopenBehavior) => void;
  onAutoNextChange: (enabled: boolean) => void;
  onTouchGesturesChange: (enabled: boolean) => void;
  miniPlayerEnabled: boolean;
  miniPlayerReady: boolean;
  miniPlayerIssue: string;
  onMiniPlayerEnabledChange: (enabled: boolean) => void;
  homePreferenceIssue: string;
  metadataSnapshot: MetadataControllerSnapshot;
  metadataReady: boolean;
  metadataInitError: string;
  metadataProviderSummary?: string;
  onOpenMetadataProviders?: () => void;
  danmakuSummary?: string;
  onOpenDanmakuSettings?: () => void;
  onRetryMetadataInitialization: () => void;
  onAutomaticMetadataChange: (enabled: boolean) => void;
  onRetryMetadata: () => void;
  onResetCatalog: () => void;
  resetCatalogDisabled: boolean;
  resetCatalogMessage: string;
}) {
  const [licenseVisible, setLicenseVisible] = useState(false);
  const [selectedLicense, setSelectedLicense] = useState<OpenSourceLicenseEntry | null>(null);
  const licenseEntries: OpenSourceLicenseEntry[] = [
    ...(openSourceLicenses.podAcknowledgements ? [openSourceLicenses.podAcknowledgements] : []),
    ...openSourceLicenses.packages,
  ];
  const appearanceLabels: Record<Appearance, string> = {
    system: '跟随系统',
    light: '浅色',
    dark: '深色',
  };

  return (
    <View style={nativeSettings ? styles.nativeSettingsPage : styles.pageBody}>
      {nativeSettings ? (
        <NativeSettings
          dark={dark}
          accent={accent}
          appearance={appearance}
          appearanceIssue={appearanceIssue}
          reduceTransparency={reduceTransparency}
          systemReduceTransparency={systemReduceTransparency}
          transparencyPreferenceIssue={transparencyPreferenceIssue}
          showContinue={showContinue}
          homePreferenceIssue={homePreferenceIssue}
          metadataSnapshot={metadataSnapshot}
          metadataReady={metadataReady}
          metadataInitError={metadataInitError}
          metadataProviderSummary={metadataProviderSummary}
          onOpenMetadataProviders={onOpenMetadataProviders}
          danmakuSummary={danmakuSummary}
          onOpenDanmakuSettings={onOpenDanmakuSettings}
          resetCatalogDisabled={resetCatalogDisabled}
          resetCatalogMessage={resetCatalogMessage}
          licenseCount={licenseEntries.length}
          bottomInset={bottomInset}
          detailBottomInset={detailBottomInset}
          onAppearanceChange={onAppearanceChange}
          onReduceTransparencyChange={onReduceTransparencyChange}
          onShowContinueChange={onShowContinueChange}
          onReopenBehaviorChange={onReopenBehaviorChange}
          onAutoNextChange={onAutoNextChange}
          onTouchGesturesChange={onTouchGesturesChange}
          miniPlayerEnabled={miniPlayerEnabled}
          miniPlayerReady={miniPlayerReady}
          miniPlayerIssue={miniPlayerIssue}
          onMiniPlayerEnabledChange={onMiniPlayerEnabledChange}
          onAutomaticMetadataChange={onAutomaticMetadataChange}
          onRetryMetadataInitialization={onRetryMetadataInitialization}
          onRetryMetadata={onRetryMetadata}
          onResetCatalog={onResetCatalog}
          onLicense={() => {
            setSelectedLicense(null);
            setLicenseVisible(true);
          }}
          onDetailChange={onDetailChange}
        />
      ) : (
        <>
          <SettingsGroup title="外观" dark={dark} secondary={secondary}>
            <View style={settingsV2Styles.row}>
              <GroupedRowIcon symbolName="paintbrush" dark={dark} />
              <View style={styles.settingCopy}>
                <Text style={[styles.settingLabel, {color: foreground}]}>主题</Text>
              </View>
              <SettingsOptionMenu
                title="主题"
                value={appearanceLabels[appearance]}
                options={(['system', 'light', 'dark'] as const).map(mode => ({
                  value: mode,
                  label: appearanceLabels[mode],
                  selected: appearance === mode,
                }))}
                dark={dark}
                tintColor={secondary}
                onSelect={next => onAppearanceChange(next as Appearance)}
              />
            </View>
            <GroupedRowDivider dark={dark} hasIcon />
            <View style={settingsV2Styles.row}>
              <GroupedRowIcon symbolName="eye" dark={dark} />
              <View style={styles.settingCopy}>
                <Text style={[styles.settingLabel, {color: foreground}]}>减少透明效果</Text>
                <Text style={[styles.settingDetail, {color: secondary}]}>
                  {transparencyPreferenceIssue || (systemReduceTransparency
                    ? 'iOS 已启用此辅助功能，玻璃表面将改用不透明背景。'
                    : '使用不透明背景替代系统玻璃表面。')}
                </Text>
              </View>
              <Switch
                accessibilityLabel="减少透明效果"
                accessibilityHint="使用不透明背景替代系统玻璃表面"
                value={reduceTransparency}
                onValueChange={onReduceTransparencyChange}
                trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}}
              />
            </View>
          </SettingsGroup>

          <SettingsGroup title="播放" dark={dark} secondary={secondary}>
            <PlaybackDefaultsSettings
              dark={dark}
              foreground={foreground}
              secondary={secondary}
              accent={accent}
              onReopenBehaviorChange={onReopenBehaviorChange}
              onAutoNextChange={onAutoNextChange}
              onTouchGesturesChange={onTouchGesturesChange}
              miniPlayerEnabled={miniPlayerEnabled}
              miniPlayerReady={miniPlayerReady}
              miniPlayerIssue={miniPlayerIssue}
              onMiniPlayerEnabledChange={onMiniPlayerEnabledChange}
            />
            <GroupedRowDivider dark={dark} hasIcon />
            <SettingRow
              dark={dark}
              icon="captions.bubble"
              title="字幕能力"
              detail="支持内置/本地/搜索/AI 双字幕、实时样式、自定义字体与 ±10s 同步。"
              status="已接入"
              foreground={foreground}
              secondary={secondary}
            />
            {onOpenDanmakuSettings ? (
              <>
                <GroupedRowDivider dark={dark} hasIcon />
                <Pressable
                  accessibilityRole="button"
                  accessibilityLabel="弹幕与屏蔽词设置"
                  onPress={onOpenDanmakuSettings}
                  style={settingsV2Styles.row}
                >
                  <GroupedRowIcon symbolName="bubble.left.and.bubble.right" dark={dark} />
                  <View style={styles.settingCopy}>
                    <Text style={[styles.settingLabel, {color: foreground}]}>弹幕与屏蔽词设置</Text>
                    <Text style={[styles.settingDetail, {color: secondary}]}>
                      配置弹弹play弹幕源、繁简转换、默认显示区域及关键词/正则屏蔽词库。
                    </Text>
                  </View>
                  <Text style={[styles.settingDetail, {color: secondary}]}>{danmakuSummary ?? '已开启'} ›</Text>
                </Pressable>
              </>
            ) : null}
          </SettingsGroup>

          <SettingsGroup title="首页" dark={dark} secondary={secondary}>
            <View style={settingsV2Styles.row}>
              <GroupedRowIcon symbolName="clock" dark={dark} />
              <View style={styles.settingCopy}>
                <Text style={[styles.settingLabel, {color: foreground}]}>显示继续观看</Text>
                <Text style={[styles.settingDetail, {color: secondary}]}>在首页显示可续播的视频。</Text>
              </View>
              <Switch
                accessibilityLabel="显示继续观看"
                accessibilityHint="控制首页续播内容的显示"
                value={showContinue}
                onValueChange={onShowContinueChange}
                trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}}
              />
            </View>
          </SettingsGroup>

          <SettingsGroup title="媒体记录" dark={dark} secondary={secondary}>
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="清空媒体记录（保留视频）"
              accessibilityState={{disabled: resetCatalogDisabled}}
              disabled={resetCatalogDisabled}
              onPress={onResetCatalog}
              style={settingsV2Styles.row}
            >
              <GroupedRowIcon symbolName="trash" dark={dark} destructive />
              <View style={styles.settingCopy}>
                <Text style={[styles.settingLabel, {color: foreground}]}>清空媒体记录（保留视频）</Text>
                <Text style={[styles.settingDetail, {color: secondary}]}>仅清空列表、来源和播放历史；不备份，不删除视频。请先关闭播放器并等待扫描结束。</Text>
              </View>
            </Pressable>
            {resetCatalogMessage ? (
              <Text accessibilityLiveRegion="polite" style={[styles.settingDetail, settingsV2Styles.message, {color: secondary}]}>
                {resetCatalogMessage}
              </Text>
            ) : null}
          </SettingsGroup>

          <SettingsGroup title="资料匹配" dark={dark} secondary={secondary}>
            <View style={settingsV2Styles.metadataWrap}>
              <MetadataSettingsControls
                snapshot={metadataSnapshot}
                ready={metadataReady}
                initializationError={metadataInitError}
                providerSummary={metadataProviderSummary}
                dark={dark}
                foreground={foreground}
                secondary={secondary}
                accent={accent}
                onAutomaticChange={onAutomaticMetadataChange}
                onRetry={onRetryMetadata}
                onRetryInitialization={onRetryMetadataInitialization}
                onOpenProviderSettings={onOpenMetadataProviders}
              />
            </View>
          </SettingsGroup>

          <SettingsGroup title="关于" dark={dark} secondary={secondary}>
            <SettingRow
              dark={dark}
              icon="info.circle"
              title="Orvex"
              detail="版本 1.0.0 · React Native 0.88.1 · VLCKit 4.x"
              status=""
              foreground={foreground}
              secondary={secondary}
            />
            <GroupedRowDivider dark={dark} hasIcon />
            <Pressable
              accessibilityRole="button"
              accessibilityLabel="开源许可"
              accessibilityHint={`查看 ${licenseEntries.length} 项第三方依赖许可`}
              onPress={() => {
                setSelectedLicense(null);
                setLicenseVisible(true);
              }}
              style={settingsV2Styles.row}
            >
              <GroupedRowIcon symbolName="doc.text" dark={dark} />
              <View style={styles.settingCopy}>
                <Text style={[styles.settingLabel, {color: foreground}]}>开源许可</Text>
                <Text style={[styles.settingDetail, {color: secondary}]}>
                  查看随应用分发的第三方依赖许可（{licenseEntries.length} 项）
                </Text>
              </View>
              <Text style={[styles.settingLabel, {color: secondary}]}>›</Text>
            </Pressable>
          </SettingsGroup>
        </>
      )}
      <Modal
        animationType="slide"
        presentationStyle="pageSheet"
        visible={licenseVisible}
        onRequestClose={() => (selectedLicense ? setSelectedLicense(null) : setLicenseVisible(false))}
      >
        <View style={[styles.licenseModal, dark ? styles.licenseModalDark : styles.licenseModalLight]}>
          <OrvexGlassSurface style={StyleSheet.absoluteFill} />
          <View style={styles.licenseHeader}>
            {selectedLicense ? (
              <Pressable accessibilityRole="button" accessibilityLabel="返回许可列表" onPress={() => setSelectedLicense(null)} style={styles.licenseHeaderAction}>
                <Text style={[styles.licenseHeaderActionText, {color: accent}]}>‹ 返回</Text>
              </Pressable>
            ) : (
              <View style={styles.licenseHeaderAction} />
            )}
            <Text style={[styles.licenseHeaderTitle, {color: foreground}]} numberOfLines={1}>
              {selectedLicense ? selectedLicense.name : '开源许可'}
            </Text>
            <Pressable accessibilityRole="button" accessibilityLabel="关闭开源许可" onPress={() => setLicenseVisible(false)} style={styles.licenseHeaderAction}>
              <Text style={[styles.licenseHeaderActionText, {color: accent}]}>完成</Text>
            </Pressable>
          </View>
          {selectedLicense ? (
            <ScrollView contentContainerStyle={styles.licenseDetailContent}>
              <Text style={[styles.licenseMeta, {color: secondary}]}>
                {selectedLicense.version ? `版本 ${selectedLicense.version} · ` : ''}
                {selectedLicense.license ?? '许可标识未声明'}
              </Text>
              {selectedLicense.source ? (
                <Text style={[styles.licenseMeta, {color: secondary}]}>来源：{selectedLicense.source}</Text>
              ) : null}
              {selectedLicense.text ? (
                <Text selectable style={[styles.licenseText, {color: foreground}]}>{selectedLicense.text}</Text>
              ) : null}
              {(selectedLicense.licenseFiles ?? []).map(file => (
                <View key={file.filename} style={styles.licenseTextBlock}>
                  <Text style={[styles.licenseMeta, {color: secondary}]}>{file.filename}</Text>
                  <Text selectable style={[styles.licenseText, {color: foreground}]}>{file.text}</Text>
                </View>
              ))}
              {!selectedLicense.text && (selectedLicense.licenseFiles ?? []).length === 0 ? (
                <Text style={[styles.licenseMeta, {color: secondary}]}>未在已安装包中找到许可文本；以上仅显示包自身声明的许可元数据。</Text>
              ) : null}
            </ScrollView>
          ) : (
            <ScrollView contentContainerStyle={styles.licenseListContent}>
              <Text style={[styles.licenseIntro, {color: secondary}]}>以下信息来自 npm 锁定依赖与 iOS CocoaPods acknowledgements。许可标识按依赖元数据展示；未提供文本的项目会明确标注。</Text>
              {licenseEntries.map((entry, index) => (
                <React.Fragment key={`${entry.name}-${entry.version ?? ''}-${index}`}>
                  {index > 0 ? <View style={styles.settingDivider} /> : null}
                  <Pressable accessibilityRole="button" onPress={() => setSelectedLicense(entry)} style={styles.licenseRow}>
                    <View style={styles.settingCopy}>
                      <Text style={[styles.settingLabel, {color: foreground}]}>{entry.name}</Text>
                      <Text style={[styles.settingDetail, {color: secondary}]} numberOfLines={2}>
                        {entry.version ? `${entry.version} · ` : ''}{entry.license ?? '许可标识未声明'}
                        {entry.text || entry.licenseFiles?.length ? '' : ' · 无许可文本'}
                      </Text>
                    </View>
                    <Text style={[styles.settingLabel, {color: secondary}]}>›</Text>
                  </Pressable>
                </React.Fragment>
              ))}
            </ScrollView>
          )}
        </View>
      </Modal>
      {!nativeSettings ? (
        <Text style={[styles.footnote, styles.appearanceNote, {color: secondary}]}>
          {homePreferenceIssue || appearanceIssue || '外观与首页偏好保存在本机；首页续播设置会在重启后恢复。'}
        </Text>
      ) : null}
    </View>
  );
}

function SettingsGroup({
  title,
  dark,
  secondary,
  children,
}: {
  title: string;
  dark: boolean;
  secondary: string;
  children: React.ReactNode;
}) {
  return (
    <View style={settingsV2Styles.groupSection}>
      <Text style={[settingsV2Styles.groupTitle, {color: secondary}]}>{title}</Text>
      <GroupedListV2 dark={dark}>{children}</GroupedListV2>
    </View>
  );
}

function SettingRow({
  dark,
  icon,
  title,
  detail,
  status,
  foreground,
  secondary,
}: {
  dark: boolean;
  icon: string;
  title: string;
  detail: string;
  status: string;
  foreground: string;
  secondary: string;
}) {
  return (
    <View style={settingsV2Styles.row}>
      <GroupedRowIcon symbolName={icon} dark={dark} />
      <View style={styles.settingCopy}>
        <Text style={[styles.settingLabel, {color: foreground}]}>
          {title}
        </Text>
        {detail.length > 0 ? (
          <Text style={[styles.settingDetail, {color: secondary}]}>
            {detail}
          </Text>
        ) : null}
      </View>
      {status.length > 0 ? (
        <Text style={[styles.statusBadge, {color: secondary}]}>{status}</Text>
      ) : null}
    </View>
  );
}

function PlaybackDefaultsSettings({
  dark,
  foreground,
  secondary,
  accent,
  onReopenBehaviorChange,
  onAutoNextChange,
  onTouchGesturesChange,
  miniPlayerEnabled,
  miniPlayerReady,
  miniPlayerIssue,
  onMiniPlayerEnabledChange,
}: {
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  onReopenBehaviorChange: (behavior: ReopenBehavior) => void;
  onAutoNextChange: (enabled: boolean) => void;
  onTouchGesturesChange: (enabled: boolean) => void;
  miniPlayerEnabled: boolean;
  miniPlayerReady: boolean;
  miniPlayerIssue: string;
  onMiniPlayerEnabledChange: (enabled: boolean) => void;
}) {
  const {preferences, ready, issue, update} = usePlayerPreferencesEditor();

  return (
    <>
      <PreferenceMenuRow
        dark={dark}
        icon="clock"
        title="重新打开视频"
        value={ready
          ? preferences.reopen === 'ask'
            ? '每次询问'
            : preferences.reopen === 'restart'
              ? '从头开始'
              : '继续上次进度'
          : '读取中…'}
        detail="再次打开时决定是否恢复上次进度。"
        foreground={foreground}
        secondary={secondary}
        options={[
          {value: 'resume', label: '继续上次进度', selected: (preferences.reopen ?? 'resume') === 'resume'},
          {value: 'ask', label: '每次询问', selected: preferences.reopen === 'ask'},
          {value: 'restart', label: '从头开始', selected: preferences.reopen === 'restart'},
        ]}
        onSelect={next => {
          const behavior = next as ReopenBehavior;
          update({reopen: behavior});
          onReopenBehaviorChange(behavior);
        }}
        disabled={!ready}
      />
      <GroupedRowDivider dark={dark} hasIcon />
      <View style={settingsV2Styles.row}>
        <GroupedRowIcon symbolName="play.rectangle.on.rectangle" dark={dark} />
        <View style={styles.settingCopy}>
          <Text style={[styles.settingLabel, {color: foreground}]}>退出自动小窗</Text>
          <Text style={[styles.settingDetail, {color: secondary}]}>{miniPlayerIssue || '退出播放页收起到小条，退出应用时自动开启系统画中画；关闭后退出将停止播放。'}</Text>
        </View>
        <Switch accessibilityLabel="退出自动小窗" value={miniPlayerEnabled} disabled={!miniPlayerReady} onValueChange={onMiniPlayerEnabledChange} trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}} />
      </View>
      <GroupedRowDivider dark={dark} hasIcon />
      <View style={settingsV2Styles.row}>
        <GroupedRowIcon symbolName="hand.tap" dark={dark} />
        <View style={styles.settingCopy}>
          <Text style={[styles.settingLabel, {color: foreground}]}>触控手势</Text>
          <Text style={[styles.settingDetail, {color: secondary}]}>双击播放/暂停、横滑定位、长按临时 2×，左右竖滑调节亮度与系统音量。</Text>
        </View>
        <Switch
          accessibilityLabel="触控手势"
          accessibilityHint="开启播放器画面上的双击、拖动、长按及竖向滑动操作"
          value={preferences.touchGestures}
          disabled={!ready}
          onValueChange={enabled => {
            update({touchGestures: enabled});
            onTouchGesturesChange(enabled);
          }}
          trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}}
        />
      </View>
      <GroupedRowDivider dark={dark} hasIcon />
      <PreferenceMenuRow
        dark={dark}
        icon="repeat"
        title="播完后行为"
        value={ready
          ? ({
              pause: '播放完暂停',
              next: '播完自动下一集（列表不循环）',
              listLoop: '播完自动下一集（列表循环）',
              singleLoop: '单集循环',
            } as Record<PlaybackEndMode, string>)[resolvePlaybackEndMode(preferences)]
          : '读取中…'}
        detail="设置视频播放结束后的暂停、下一集连播或单集循环策略。"
        foreground={foreground}
        secondary={secondary}
        options={[
          {value: 'pause', label: '播放完暂停', selected: resolvePlaybackEndMode(preferences) === 'pause'},
          {value: 'next', label: '播完自动下一集（列表不循环）', selected: resolvePlaybackEndMode(preferences) === 'next'},
          {value: 'listLoop', label: '播完自动下一集（列表循环）', selected: resolvePlaybackEndMode(preferences) === 'listLoop'},
          {value: 'singleLoop', label: '单集循环', selected: resolvePlaybackEndMode(preferences) === 'singleLoop'},
        ]}
        onSelect={next => {
          const mode = next as PlaybackEndMode;
          const nextAutoNext = mode === 'next' || mode === 'listLoop';
          update({endMode: mode, autoNext: nextAutoNext});
          onAutoNextChange(nextAutoNext);
        }}
        disabled={!ready}
      />
      <GroupedRowDivider dark={dark} hasIcon />
      <PreferenceMenuRow
        dark={dark}
        icon="speedometer"
        title="默认播放速度"
        value={ready ? `${preferences.rate}×` : '读取中…'}
        detail={issue}
        foreground={foreground}
        secondary={secondary}
        options={PLAYBACK_RATES.map(rate => ({
          value: String(rate),
          label: `${rate}×`,
          selected: preferences.rate === rate,
        }))}
        onSelect={next => {
          const rate = PLAYBACK_RATES.find(item => String(item) === next);
          if (rate !== undefined) update({rate: rate as PlaybackRate});
        }}
        disabled={!ready}
      />
      <GroupedRowDivider dark={dark} hasIcon />
      <PreferenceMenuRow
        dark={dark}
        icon="aspectratio"
        title="默认画面适配"
        value={ready ? (preferences.fit === 'fill' ? '填充' : preferences.fit === 'stretch' ? '拉伸' : '自动') : '读取中…'}
        detail={ready && preferences.fit === 'fill' ? '填充画面可能裁切边缘。' : ready && preferences.fit === 'stretch' ? '拉伸至屏幕宽高比。' : ''}
        foreground={foreground}
        secondary={secondary}
        options={[
          {value: 'full', label: '自动', selected: preferences.fit === 'full'},
          {value: 'stretch', label: '拉伸', selected: preferences.fit === 'stretch'},
          {value: 'fill', label: '填充', selected: preferences.fit === 'fill'},
        ]}
        onSelect={next => update({fit: next as VideoFit})}
        disabled={!ready}
      />
    </>
  );
}

function PreferenceMenuRow({
  dark,
  icon,
  title,
  value,
  detail,
  foreground,
  secondary,
  options,
  onSelect,
  disabled,
}: {
  dark: boolean;
  icon: string;
  title: string;
  value: string;
  detail: string;
  foreground: string;
  secondary: string;
  options: Array<{value: string; label: string; selected: boolean}>;
  onSelect: (value: string) => void;
  disabled: boolean;
}) {
  return (
    <View style={settingsV2Styles.row}>
      <GroupedRowIcon symbolName={icon} dark={dark} />
      <View style={styles.settingCopy}>
        <Text style={[styles.settingLabel, {color: foreground}]}>{title}</Text>
        {detail ? <Text style={[styles.settingDetail, {color: secondary}]}>{detail}</Text> : null}
      </View>
      <SettingsOptionMenu
        title={title}
        value={value}
        options={options}
        dark={dark}
        tintColor={secondary}
        disabled={disabled}
        onSelect={onSelect}
      />
    </View>
  );
}

const settingsV2Styles = StyleSheet.create({
  groupSection: {gap: 8},
  groupTitle: {...orvexType.footnote, fontWeight: '600', paddingLeft: 4},
  row: {minHeight: 54, paddingHorizontal: 16, paddingVertical: 10, flexDirection: 'row', alignItems: 'center', gap: 12},
  metadataWrap: {paddingHorizontal: 16, paddingVertical: 6},
  message: {paddingHorizontal: 16, paddingBottom: 12},
});
