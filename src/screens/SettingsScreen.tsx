import React, {useRef, useState} from 'react';
import {
  ActionSheetIOS,
  findNodeHandle,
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
  type PlaybackRate,
  type ReopenBehavior,
  type VideoFit,
} from '../settings/playerPreferenceStore';
import {usePlayerPreferencesEditor} from '../settings/usePlayerPreferencesEditor';
import {orvexType} from '../ui/designTokens';
import {styles} from '../ui/styles';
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
  onRetryMetadataInitialization: () => void;
  onAutomaticMetadataChange: (enabled: boolean) => void;
  onRetryMetadata: () => void;
  onResetCatalog: () => void;
  resetCatalogDisabled: boolean;
  resetCatalogMessage: string;
}) {
  const appearanceAnchor = useRef<React.ComponentRef<typeof View>>(null);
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

  function chooseAppearance() {
    const modes: Appearance[] = ['system', 'light', 'dark'];
    const options = [
      ...modes.map(mode => `${mode === appearance ? '✓ ' : ''}${appearanceLabels[mode]}`),
      '取消',
    ];
    const anchor = findNodeHandle(appearanceAnchor.current);
    ActionSheetIOS.showActionSheetWithOptions(
      {
        title: '主题',
        options,
        cancelButtonIndex: options.length - 1,
        anchor: anchor ?? undefined,
        userInterfaceStyle: dark ? 'dark' : 'light',
        tintColor: accent,
      },
      index => {
        const selectedAppearance = modes[index];
        if (selectedAppearance !== undefined) onAppearanceChange(selectedAppearance);
      },
    );
  }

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
            <View ref={appearanceAnchor} collapsable={false}>
              <Pressable
                accessibilityRole="button"
                accessibilityLabel={`主题，${appearanceLabels[appearance]}`}
                onPress={chooseAppearance}
                style={settingsV2Styles.row}
              >
                <GroupedRowIcon symbolName="paintbrush" dark={dark} />
                <View style={styles.settingCopy}>
                  <Text style={[styles.settingLabel, {color: foreground}]}>主题</Text>
                </View>
                <Text style={[styles.preferenceSettingValue, {color: secondary}]}>
                  {appearanceLabels[appearance]}  ›
                </Text>
              </Pressable>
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
              title="外挂字幕"
              detail="播放页可选择外置字幕；样式与同步设置尚未迁移。"
              status="部分接入"
              foreground={foreground}
              secondary={secondary}
            />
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
                dark={dark}
                foreground={foreground}
                secondary={secondary}
                accent={accent}
                onAutomaticChange={onAutomaticMetadataChange}
                onRetry={onRetryMetadata}
                onRetryInitialization={onRetryMetadataInitialization}
              />
            </View>
          </SettingsGroup>

          <SettingsGroup title="关于" dark={dark} secondary={secondary}>
            <SettingRow
              dark={dark}
              icon="info.circle"
              title="Orvex RN"
              detail="版本 1.0 · React Native 0.88.1 · MobileVLCKit 3.7.5"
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
  const reopenAnchor = useRef<React.ComponentRef<typeof View>>(null);
  const rateAnchor = useRef<React.ComponentRef<typeof View>>(null);
  const fitAnchor = useRef<React.ComponentRef<typeof View>>(null);

  function chooseRate() {
    const rates: PlaybackRate[] = [...PLAYBACK_RATES];
    const options = [
      ...rates.map(rate => `${rate === preferences.rate ? '✓ ' : ''}${rate}×`),
      '取消',
    ];
    const anchor = findNodeHandle(rateAnchor.current);
    ActionSheetIOS.showActionSheetWithOptions(
      {
        title: '默认播放速度',
        options,
        cancelButtonIndex: options.length - 1,
        anchor: anchor ?? undefined,
        userInterfaceStyle: dark ? 'dark' : 'light',
        tintColor: accent,
      },
      index => {
        const selectedRate = rates[index];
        if (selectedRate !== undefined) update({rate: selectedRate});
      },
    );
  }

  function chooseReopenBehavior() {
    const behaviors: {value: ReopenBehavior; label: string}[] = [
      {value: 'resume', label: '继续上次进度'},
      {value: 'ask', label: '每次询问'},
      {value: 'restart', label: '从头开始'},
    ];
    const options = [
      ...behaviors.map(behavior => `${behavior.value === (preferences.reopen ?? 'resume') ? '✓ ' : ''}${behavior.label}`),
      '取消',
    ];
    const anchor = findNodeHandle(reopenAnchor.current);
    ActionSheetIOS.showActionSheetWithOptions(
      {
        title: '重新打开视频',
        options,
        cancelButtonIndex: options.length - 1,
        anchor: anchor ?? undefined,
        userInterfaceStyle: dark ? 'dark' : 'light',
        tintColor: accent,
      },
      index => {
        const selectedBehavior = behaviors[index]?.value;
        if (selectedBehavior !== undefined) {
          onReopenBehaviorChange(selectedBehavior);
          update({reopen: selectedBehavior});
        }
      },
    );
  }

  function chooseFit() {
    const fits: {value: VideoFit; label: string}[] = [
      {value: 'full', label: '完整显示'},
      {value: 'fill', label: '填满画面'},
    ];
    const options = [
      ...fits.map(option => `${option.value === preferences.fit ? '✓ ' : ''}${option.label}`),
      '取消',
    ];
    const anchor = findNodeHandle(fitAnchor.current);
    ActionSheetIOS.showActionSheetWithOptions(
      {
        title: '默认画面适配',
        options,
        cancelButtonIndex: options.length - 1,
        anchor: anchor ?? undefined,
        userInterfaceStyle: dark ? 'dark' : 'light',
        tintColor: accent,
      },
      index => {
        const selectedFit = fits[index]?.value;
        if (selectedFit !== undefined) update({fit: selectedFit});
      },
    );
  }

  return (
    <>
      <View ref={reopenAnchor} collapsable={false}>
        <PreferenceSettingRow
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
          onPress={chooseReopenBehavior}
          disabled={!ready}
        />
      </View>
      <GroupedRowDivider dark={dark} hasIcon />
      <View style={settingsV2Styles.row}>
        <GroupedRowIcon symbolName="play.rectangle.on.rectangle" dark={dark} />
        <View style={styles.settingCopy}>
          <Text style={[styles.settingLabel, {color: foreground}]}>迷你播放器</Text>
          <Text style={[styles.settingDetail, {color: secondary}]}>{miniPlayerIssue || '退出播放页后暂停并收起到小条；关闭后退出会停止播放。'}</Text>
        </View>
        <Switch accessibilityLabel="迷你播放器" value={miniPlayerEnabled} disabled={!miniPlayerReady} onValueChange={onMiniPlayerEnabledChange} trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}} />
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
            onTouchGesturesChange(enabled);
            update({touchGestures: enabled});
          }}
          trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}}
        />
      </View>
      <GroupedRowDivider dark={dark} hasIcon />
      <View style={settingsV2Styles.row}>
        <GroupedRowIcon symbolName="forward.end" dark={dark} />
        <View style={styles.settingCopy}>
          <Text style={[styles.settingLabel, {color: foreground}]}>自动播放下一集</Text>
          <Text style={[styles.settingDetail, {color: secondary}]}>
            仅在同一确认作品中下一集集号连续且唯一时自动推进。
          </Text>
        </View>
        <Switch
          accessibilityLabel="自动播放下一集"
          accessibilityHint="只在同一作品的相邻分集之间自动推进"
          value={preferences.autoNext}
          disabled={!ready}
          onValueChange={enabled => {
            onAutoNextChange(enabled);
            update({autoNext: enabled});
          }}
          trackColor={{false: dark ? '#4B5565' : '#C7CDD5', true: accent}}
        />
      </View>
      <GroupedRowDivider dark={dark} hasIcon />
      <View ref={rateAnchor} collapsable={false}>
        <PreferenceSettingRow
          dark={dark}
          icon="speedometer"
          title="默认播放速度"
          value={ready ? `${preferences.rate}×` : '读取中…'}
          detail={issue}
          foreground={foreground}
          secondary={secondary}
          onPress={chooseRate}
          disabled={!ready}
        />
      </View>
      <GroupedRowDivider dark={dark} hasIcon />
      <View ref={fitAnchor} collapsable={false}>
        <PreferenceSettingRow
          dark={dark}
          icon="aspectratio"
          title="默认画面适配"
          value={ready ? (preferences.fit === 'fill' ? '填满画面' : '完整显示') : '读取中…'}
          detail={ready && preferences.fit === 'fill' ? '填满画面可能裁切边缘。' : ''}
          foreground={foreground}
          secondary={secondary}
          onPress={chooseFit}
          disabled={!ready}
        />
      </View>
    </>
  );
}

function PreferenceSettingRow({
  dark,
  icon,
  title,
  value,
  detail,
  foreground,
  secondary,
  onPress,
  disabled,
}: {
  dark: boolean;
  icon: string;
  title: string;
  value: string;
  detail: string;
  foreground: string;
  secondary: string;
  onPress: () => void;
  disabled: boolean;
}) {
  return (
    <Pressable
      accessibilityRole="button"
      accessibilityLabel={`${title}，${value}`}
      disabled={disabled}
      onPress={onPress}
      style={settingsV2Styles.row}
    >
      <GroupedRowIcon symbolName={icon} dark={dark} />
      <View style={styles.settingCopy}>
        <Text style={[styles.settingLabel, {color: foreground}]}>{title}</Text>
        {detail ? <Text style={[styles.settingDetail, {color: secondary}]}>{detail}</Text> : null}
      </View>
      <Text style={[styles.preferenceSettingValue, {color: secondary}]}>{value}  ›</Text>
    </Pressable>
  );
}

const settingsV2Styles = StyleSheet.create({
  groupSection: {gap: 8},
  groupTitle: {...orvexType.footnote, fontWeight: '600', paddingLeft: 4},
  row: {minHeight: 54, paddingHorizontal: 16, paddingVertical: 10, flexDirection: 'row', alignItems: 'center', gap: 12},
  metadataWrap: {paddingHorizontal: 16, paddingVertical: 6},
  message: {paddingHorizontal: 16, paddingBottom: 12},
});
