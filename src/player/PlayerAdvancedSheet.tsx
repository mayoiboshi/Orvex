import React from 'react';
import {Text, View} from 'react-native';
import Slider from '@react-native-community/slider';

import {parseAnimeFilename} from '../media/animeFilename';
import {PLAYBACK_RATES, type PlaybackRate, type VideoFit} from '../settings/playerPreferenceStore';
import {GlassCard} from '../ui/mediaComponents';
import {styles} from '../ui/styles';
import {PlayerOption, QueueStepButton} from './PlayerControlsChrome';
import type {PlayerPlaybackRequest, PlayerTracksSnapshot} from './playerTypes';

export function PlayerAdvancedSheet({
  request,
  dark,
  foreground,
  secondary,
  accent,
  nativeGeneration,
  currentRate,
  currentFit,
  outputVolume,
  outputVolumeType,
  displayBrightness,
  tracks,
  controlStatus,
  danmakuEnabled,
  danmakuAreaRatio,
  castActive,
  castDeviceName,
  statsHudEnabled,
  videoAdjustPreset,
  onQueueSelect,
  onOpenChildSheet,
  onOpenDanmakuSettings,
  onSendCommand,
  onOutputVolumeChange,
  onDisplayBrightnessChange,
  onQueueDisplayLevelPreview,
}: {
  request: PlayerPlaybackRequest | null;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
  nativeGeneration: string | null;
  currentRate: PlaybackRate;
  currentFit: VideoFit;
  outputVolume: number | null;
  outputVolumeType: 'systemVolume' | 'playerVolume' | null;
  displayBrightness: number | null;
  tracks: PlayerTracksSnapshot | null;
  controlStatus: string;
  danmakuEnabled?: boolean;
  danmakuAreaRatio?: number;
  castActive?: boolean;
  castDeviceName?: string;
  statsHudEnabled?: boolean;
  videoAdjustPreset?: string;
  onQueueSelect: (index: number) => void;
  onOpenChildSheet: (target: 'subtitles' | 'queue') => void;
  onOpenDanmakuSettings?: () => void;
  onSendCommand: (type: string, value: number | string | boolean) => boolean;
  onOutputVolumeChange: (value: number) => void;
  onDisplayBrightnessChange: (value: number) => void;
  onQueueDisplayLevelPreview: (type: 'systemVolume' | 'playerVolume' | 'brightness', value: number) => void;
}) {
  return (
    <GlassCard dark={dark} contentStyle={styles.playerSettingsCard}>
      {request?.queue && request.queueIndex !== undefined ? (
        <View testID="playback-episode-queue" style={styles.playbackQueue}>
          <Text accessibilityLiveRegion="polite" style={[styles.settingLabel, {color: foreground}]}>
            {`第 ${parseAnimeFilename(request.media.name).episode ?? request.queueIndex + 1} 集 · ${request.queueIndex + 1} / ${request.queue.length}`}
          </Text>
          <View style={styles.playbackQueueButtons}>
            <QueueStepButton
              label="上一集"
              disabled={request.queueIndex <= 0}
              foreground={foreground}
              accent={accent}
              onPress={() => onQueueSelect(request.queueIndex! - 1)}
            />
            <QueueStepButton
              label="下一集"
              disabled={request.queueIndex >= request.queue.length - 1}
              foreground={foreground}
              accent={accent}
              onPress={() => onQueueSelect(request.queueIndex! + 1)}
            />
            <QueueStepButton
              label="选集"
              disabled={false}
              foreground={foreground}
              accent={accent}
              onPress={() => onOpenChildSheet('queue')}
            />
          </View>
        </View>
      ) : null}
      <Text style={[styles.sectionTitle, {color: foreground}]}>播放控制</Text>
      <Text style={[styles.settingLabel, {color: secondary}]}>播放速度</Text>
      <View style={styles.playerOptionRow}>
        {PLAYBACK_RATES.map(rate => (
          <PlayerOption
            key={rate}
            label={`${rate}×`}
            selected={currentRate === rate}
            disabled={!nativeGeneration}
            foreground={foreground}
            accent={accent}
            onPress={() => onSendCommand('rate', rate)}
          />
        ))}
      </View>
      <Text style={[styles.settingLabel, {color: secondary}]}>画面适配</Text>
      <View style={styles.playerOptionRow}>
        {([
          {value: 'full', label: '自动'},
          {value: 'stretch', label: '拉伸'},
          {value: 'fill', label: '填充'},
        ] as {value: VideoFit; label: string}[]).map(option => (
          <PlayerOption
            key={option.value}
            label={option.label}
            selected={currentFit === option.value}
            disabled={!nativeGeneration}
            foreground={foreground}
            accent={accent}
            onPress={() => onSendCommand('fit', option.value)}
          />
        ))}
      </View>
      <Text style={[styles.settingLabel, {color: secondary}]}>
        {outputVolumeType === 'systemVolume' ? '系统音量' : '音量'}{outputVolume === null ? '（读取中…）' : `（${Math.round(outputVolume)}%）`}
      </Text>
      <Slider
        testID="player-volume-slider"
        accessibilityLabel={outputVolumeType === 'systemVolume' ? '系统音量' : '音量'}
        accessibilityValue={outputVolume === null ? undefined : {min: 0, max: 100, now: Math.round(outputVolume), text: `${Math.round(outputVolume)}%`}}
        minimumValue={0}
        maximumValue={100}
        step={1}
        value={outputVolume ?? 100}
        disabled={!nativeGeneration || outputVolume === null}
        minimumTrackTintColor={accent}
        maximumTrackTintColor={dark ? '#455065' : '#CBD3DF'}
        thumbTintColor={accent}
        onValueChange={value => {
          onOutputVolumeChange(value);
          if (outputVolumeType) onQueueDisplayLevelPreview(outputVolumeType, Math.round(value));
        }}
        onSlidingComplete={value => {
          onOutputVolumeChange(value);
          if (outputVolumeType) onQueueDisplayLevelPreview(outputVolumeType, Math.round(value));
        }}
        style={styles.playerLevelSlider}
      />
      <Text style={[styles.settingLabel, {color: secondary}]}>
        亮度{displayBrightness === null ? '（请使用系统控制）' : `（${Math.round(displayBrightness)}%）`}
      </Text>
      {displayBrightness === null ? (
        <Text style={[styles.settingDetail, {color: secondary}]}>当前设备不提供应用内屏幕亮度调节。</Text>
      ) : (
        <Slider
          testID="player-brightness-slider"
          accessibilityLabel="亮度"
          accessibilityValue={{min: 5, max: 100, now: Math.round(displayBrightness), text: `${Math.round(displayBrightness)}%`}}
          minimumValue={5}
          maximumValue={100}
          step={1}
          value={displayBrightness}
          disabled={!nativeGeneration}
          minimumTrackTintColor={accent}
          maximumTrackTintColor={dark ? '#455065' : '#CBD3DF'}
          thumbTintColor={accent}
          onValueChange={value => {
            onDisplayBrightnessChange(value);
            onQueueDisplayLevelPreview('brightness', Math.round(value));
          }}
          onSlidingComplete={value => {
            onDisplayBrightnessChange(value);
            onQueueDisplayLevelPreview('brightness', Math.round(value));
          }}
          style={styles.playerLevelSlider}
        />
      )}
      <Text style={[styles.settingLabel, {color: secondary}]}>内嵌音轨</Text>
      <View style={styles.playerOptionRow}>
        <PlayerOption
          label="关闭音轨"
          selected={tracks?.selectedAudio === -1}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('audioTrack', -1)}
        />
        <PlayerOption
          label="自动选择（VLC 默认音轨）"
          selected={Boolean(tracks?.audioDefaultReady && tracks.defaultAudio >= 0 && tracks.selectedAudio === tracks.defaultAudio)}
          disabled={!nativeGeneration || !tracks?.audioReady || !tracks.audioDefaultReady || tracks.defaultAudio < 0}
          hint={tracks?.audioDefaultReady && tracks.defaultAudio < 0 ? 'VLC 当前没有可恢复的默认音轨' : '正在读取 VLC 默认音轨'}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('audioAuto', 0)}
        />
        {tracks?.audio.map(track => (
          <PlayerOption
            key={track.id}
            label={track.name}
            selected={tracks.selectedAudio === track.id}
            disabled={!nativeGeneration}
            foreground={foreground}
            accent={accent}
            onPress={() => onSendCommand('audioTrack', track.id)}
          />
        ))}
        {tracks && !tracks.audioReady ? <Text style={[styles.bodyText, {color: secondary}]}>正在读取音轨…</Text> : null}
        {tracks?.audioReady && tracks.audio.length === 0 ? <Text style={[styles.bodyText, {color: secondary}]}>没有可用音轨</Text> : null}
      </View>
      <Text style={[styles.settingLabel, {color: secondary}]}>字幕轨道（内嵌与外置）</Text>
      <Text style={[styles.bodyText, {color: secondary}]}>支持 SRT、ASS、SSA 和 WebVTT；外置字幕仅用于当前播放会话。</Text>
      <View style={styles.playerOptionRow}>
        <PlayerOption
          label="选择外置字幕"
          selected={false}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('externalSubtitlePick', '')}
        />
        <PlayerOption
          label="关闭字幕"
          selected={tracks?.selectedSubtitle === -1}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('subtitleTrack', -1)}
        />
        <PlayerOption
          label="自动选择（VLC 默认字幕）"
          selected={Boolean(tracks?.subtitleDefaultReady && tracks.defaultSubtitle >= 0 && tracks.selectedSubtitle === tracks.defaultSubtitle)}
          disabled={!nativeGeneration || !tracks?.subtitleReady || !tracks.subtitleDefaultReady || tracks.defaultSubtitle < 0}
          hint={tracks?.subtitleDefaultReady && tracks.defaultSubtitle < 0 ? 'VLC 当前没有可恢复的默认字幕轨道' : '正在读取 VLC 默认字幕'}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('subtitleAuto', 0)}
        />
        {tracks?.subtitles.map(track => (
          <PlayerOption
            key={track.id}
            label={track.name}
            selected={tracks.selectedSubtitle === track.id}
            disabled={!nativeGeneration}
            foreground={foreground}
            accent={accent}
            onPress={() => onSendCommand('subtitleTrack', track.id)}
          />
        ))}
        <PlayerOption
          label="字幕设置…"
          selected={false}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onOpenChildSheet('subtitles')}
        />
        {tracks && !tracks.subtitleReady ? <Text style={[styles.bodyText, {color: secondary}]}>正在读取字幕…</Text> : null}
        {tracks?.subtitleReady && tracks.subtitles.length === 0 ? <Text style={[styles.bodyText, {color: secondary}]}>没有可用字幕</Text> : null}
      </View>
      <Text style={[styles.settingLabel, {color: secondary}]}>弹幕</Text>
      <View testID="player-danmaku-controls" style={styles.playerOptionRow}>
        <PlayerOption
          label="弹幕开启"
          selected={danmakuEnabled ?? true}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('danmakuEnabled', true)}
        />
        <PlayerOption
          label="弹幕关闭"
          selected={danmakuEnabled === false}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('danmakuEnabled', false)}
        />
        {(
          [
            {label: '1/4 屏', ratio: 0.25},
            {label: '半屏', ratio: 0.5},
            {label: '3/4 屏', ratio: 0.75},
            {label: '全屏', ratio: 1.0},
          ] as const
        ).map(area => (
          <PlayerOption
            key={area.label}
            label={area.label}
            selected={Math.abs((danmakuAreaRatio ?? 0.5) - area.ratio) < 0.05}
            disabled={!nativeGeneration}
            foreground={foreground}
            accent={accent}
            onPress={() => onSendCommand('danmakuArea', area.ratio)}
          />
        ))}
        <PlayerOption
          label="-0.5s"
          selected={false}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('danmakuOffsetDelta', -0.5)}
        />
        <PlayerOption
          label="偏移归零"
          selected={false}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('danmakuOffsetDelta', 0)}
        />
        <PlayerOption
          label="+0.5s"
          selected={false}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('danmakuOffsetDelta', 0.5)}
        />
        <PlayerOption
          label="导入本地 XML/JSON…"
          selected={false}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('danmakuPickLocal', '')}
        />
        {onOpenDanmakuSettings ? (
          <PlayerOption
            label="弹幕与屏蔽词设置…"
            selected={false}
            foreground={foreground}
            accent={accent}
            onPress={onOpenDanmakuSettings}
          />
        ) : null}
      </View>
      <Text style={[styles.settingLabel, {color: secondary}]}>画面色彩与诊断</Text>
      <View testID="player-color-diagnostics-controls" style={styles.playerOptionRow}>
        {(
          [
            {id: 'standard', label: '标准'},
            {id: 'anime', label: '清透动漫'},
            {id: 'cinema', label: '影院浓郁'},
            {id: 'soft', label: '护眼柔光'},
          ] as const
        ).map(preset => (
          <PlayerOption
            key={preset.id}
            label={preset.label}
            selected={(videoAdjustPreset ?? 'standard') === preset.id}
            disabled={!nativeGeneration}
            foreground={foreground}
            accent={accent}
            onPress={() => onSendCommand('videoAdjustPreset', preset.id)}
          />
        ))}
        <PlayerOption
          label="精细调节 / 对比…"
          selected={false}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('openVideoAdjust', '')}
        />
        <PlayerOption
          label={statsHudEnabled ? '关闭信息 HUD' : '开启信息 HUD'}
          selected={Boolean(statsHudEnabled)}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('statsHud', !statsHudEnabled)}
        />
      </View>
      <Text style={[styles.settingLabel, {color: secondary}]}>DLNA 投屏</Text>
      <View testID="player-cast-controls" style={styles.playerOptionRow}>
        <PlayerOption
          label={castActive && castDeviceName ? `更换设备（${castDeviceName}）…` : '选择 DLNA 投屏设备…'}
          selected={Boolean(castActive)}
          disabled={!nativeGeneration}
          foreground={foreground}
          accent={accent}
          onPress={() => onSendCommand('castOpenPicker', '')}
        />
        {castActive ? (
          <PlayerOption
            label="结束投屏"
            selected={false}
            disabled={!nativeGeneration}
            foreground={foreground}
            accent={accent}
            onPress={() => onSendCommand('castDisconnect', '')}
          />
        ) : null}
      </View>
      <Text testID="player-control-status" accessibilityLiveRegion="polite" style={[styles.bodyText, {color: secondary}]}>
        {controlStatus || (tracks ? '轨道列表来自当前 VLC 会话。' : '正在读取当前会话的音轨与字幕…')}
      </Text>
    </GlassCard>
  );
}
