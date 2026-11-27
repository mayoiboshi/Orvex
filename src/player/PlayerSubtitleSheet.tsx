import React from 'react';
import {Modal, Pressable, ScrollView, StyleSheet, Text, View} from 'react-native';
import Slider from '@react-native-community/slider';

import {OrvexGlassSurface} from '../native/OrvexGlassSurface';
import {normalizeSubtitleDelaySeconds} from '../settings/subtitleDelayPreferenceStore';
import type {useAISubtitleSettings} from '../settings/useAISubtitleSettings';
import {
  AI_OUTPUT_MODE_LABELS,
  AI_SOURCE_LANGUAGE_LABELS,
  type AISubtitleOutputMode,
  type AISubtitleSourceLanguage,
} from '../subtitles/aiSubtitles';
import {styles} from '../ui/styles';
import {PlayerOption} from './PlayerControlsChrome';

type AISubtitlesController = ReturnType<typeof useAISubtitleSettings>;

export function PlayerSubtitleSheet({
  visible,
  dark,
  foreground,
  secondary,
  accent,
  subtitleDelayDraftSeconds,
  onSubtitleDelayDraftChange,
  onSubmitSubtitleDelay,
  subtitlePreferenceReady,
  subtitleTracksReady,
  pendingCommandType,
  controlStatus,
  nativeGeneration,
  aiSubtitles,
  onSendCommand,
  onClose,
  onDismiss,
}: {
  visible: boolean;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  subtitleDelayDraftSeconds: number;
  onSubtitleDelayDraftChange: (value: number) => void;
  onSubmitSubtitleDelay: (value: number) => void;
  subtitlePreferenceReady: boolean;
  subtitleTracksReady: boolean;
  pendingCommandType: string | null;
  controlStatus: string;
  nativeGeneration: string | null;
  aiSubtitles: AISubtitlesController;
  onSendCommand: (type: string, value: number | string | boolean) => boolean;
  onClose: () => void;
  onDismiss: () => void;
}) {
  const delayControlsDisabled = !subtitlePreferenceReady || !subtitleTracksReady || Boolean(pendingCommandType);
  const aiButtonDisabled = !nativeGeneration || !aiSubtitles.supported || Boolean(pendingCommandType);

  return (
    <Modal
      animationType="slide"
      presentationStyle="pageSheet"
      testID="player-subtitle-modal"
      visible={visible}
      onRequestClose={onClose}
      onDismiss={onDismiss}
    >
      <View style={[styles.licenseModal, dark ? styles.licenseModalDark : styles.licenseModalLight]}>
        <OrvexGlassSurface style={StyleSheet.absoluteFill} />
        <View style={styles.licenseHeader}>
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="关闭字幕设置"
            onPress={onClose}
            style={styles.licenseHeaderAction}
          >
            <Text style={[styles.licenseHeaderActionText, {color: accent}]}>完成</Text>
          </Pressable>
          <Text style={[styles.licenseHeaderTitle, {color: foreground}]}>字幕设置</Text>
          <View style={styles.licenseHeaderAction} />
        </View>
        <ScrollView contentContainerStyle={styles.subtitleDelaySheetContent}>
          <Text style={[styles.sectionTitle, {color: foreground}]}>同步延迟</Text>
          <Text style={[styles.bodyText, {color: secondary}]}>正值让字幕较晚显示，负值让字幕较早显示。拖动后松开以应用。</Text>
          <Text accessibilityLiveRegion="polite" style={[styles.subtitleDelayValue, {color: foreground}]}>
            {subtitleDelayDraftSeconds > 0
              ? `字幕较晚 ${subtitleDelayDraftSeconds.toFixed(1)} 秒`
              : subtitleDelayDraftSeconds < 0
                ? `字幕较早 ${Math.abs(subtitleDelayDraftSeconds).toFixed(1)} 秒`
                : '同步（0.0 秒）'}
          </Text>
          <Slider
            testID="subtitle-delay-slider"
            accessibilityLabel="字幕同步延迟"
            accessibilityValue={{
              min: -10,
              max: 10,
              now: subtitleDelayDraftSeconds,
              text: `${subtitleDelayDraftSeconds.toFixed(1)} 秒`,
            }}
            minimumValue={-10}
            maximumValue={10}
            step={0.1}
            value={subtitleDelayDraftSeconds}
            minimumTrackTintColor={accent}
            maximumTrackTintColor={dark ? '#596273' : '#C4CBD4'}
            thumbTintColor={accent}
            disabled={delayControlsDisabled}
            onValueChange={value => onSubtitleDelayDraftChange(normalizeSubtitleDelaySeconds(value))}
            onSlidingComplete={onSubmitSubtitleDelay}
            style={styles.subtitleDelaySlider}
          />
          <Pressable
            accessibilityRole="button"
            accessibilityLabel="重置字幕延迟为 0 秒"
            accessibilityState={{disabled: delayControlsDisabled}}
            disabled={delayControlsDisabled}
            onPress={() => onSubmitSubtitleDelay(0)}
            style={[styles.subtitleDelayReset, {borderColor: `${accent}70`}]}
          >
            <Text style={[styles.subtitleDelayResetText, {color: accent}]}>重置为 0 秒</Text>
          </Pressable>
          <Text accessibilityLiveRegion="polite" style={[styles.bodyText, {color: secondary}]}>
            {pendingCommandType === 'subtitleDelay' ? '正在等待 VLC 确认…' : controlStatus}
          </Text>
          <Text style={[styles.sectionTitle, {color: foreground}]}>AI 离线字幕</Text>
          <Text style={[styles.bodyText, {color: secondary}]}>
            {`识别：${aiSubtitles.state.selectedModelTitle} · 翻译：${aiSubtitles.state.selectedTranslationModelTitle} · 本机离线处理。`}
          </Text>
          <View style={styles.playerOptionRow}>
            {(['auto', 'ja', 'en', 'zh'] as const).map(lang => (
              <PlayerOption
                key={lang}
                label={AI_SOURCE_LANGUAGE_LABELS[lang]}
                selected={aiSubtitles.state.sourceLanguage === lang}
                disabled={!aiSubtitles.supported || aiSubtitles.state.job.isGenerating}
                foreground={foreground}
                accent={accent}
                onPress={() => {
                  aiSubtitles.selectSourceLanguage(lang as AISubtitleSourceLanguage).catch(() => {});
                }}
              />
            ))}
          </View>
          <View style={styles.playerOptionRow}>
            {(['bilingual', 'chinese', 'original'] as const).map(mode => (
              <PlayerOption
                key={mode}
                label={AI_OUTPUT_MODE_LABELS[mode]}
                selected={aiSubtitles.state.outputMode === mode}
                disabled={!aiSubtitles.supported || aiSubtitles.state.job.isGenerating}
                foreground={foreground}
                accent={accent}
                onPress={() => {
                  aiSubtitles.selectOutputMode(mode as AISubtitleOutputMode).catch(() => {});
                }}
              />
            ))}
          </View>
          <Pressable
            testID="ai-subtitle-generate-button"
            accessibilityRole="button"
            accessibilityLabel={aiSubtitles.state.job.isGenerating ? '取消 AI 字幕生成' : '生成 AI 字幕'}
            accessibilityState={{disabled: aiButtonDisabled}}
            disabled={aiButtonDisabled}
            onPress={() => {
              onSendCommand(aiSubtitles.state.job.isGenerating ? 'aiCancel' : 'aiGenerate', '');
            }}
            style={[
              styles.subtitleDelayReset,
              {borderColor: `${accent}70`},
              aiButtonDisabled && styles.playerOptionDisabled,
            ]}
          >
            <Text style={[styles.subtitleDelayResetText, {color: accent}]}>
              {aiSubtitles.state.job.isGenerating ? '取消生成' : '生成 AI 字幕'}
            </Text>
          </Pressable>
          <Text accessibilityLiveRegion="polite" style={[styles.bodyText, {color: secondary}]}>
            {aiSubtitles.state.job.isGenerating
              ? `${aiSubtitles.state.job.statusMessage || '正在离线生成 AI 字幕…'} (${Math.round(aiSubtitles.state.job.progress * 100)}%)`
              : aiSubtitles.actionIssue || aiSubtitles.state.job.lastError || (aiSubtitles.supported ? '首次使用若尚未下载模型，将先自动获取离线模型。' : '当前运行环境不支持本地 AI 字幕')}
          </Text>
        </ScrollView>
      </View>
    </Modal>
  );
}
