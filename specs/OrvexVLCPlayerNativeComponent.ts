import type {HostComponent, ViewProps} from 'react-native';
import type {CodegenTypes} from 'react-native';
import {codegenNativeComponent} from 'react-native';

export type PlaybackEvent = Readonly<{
  type: string;
  sessionId: string;
  mediaId?: string;
  relativePath?: string;
  name?: string;
  positionMs?: CodegenTypes.Int32;
  durationMs?: CodegenTypes.Int32;
  isPlaying?: boolean;
  error?: string;
  controlRequestId?: string;
  controlType?: string;
  controlValue?: string;
  controlError?: string;
  tracksJson?: string;
  generation?: string;
}>;

export interface NativeProps extends ViewProps {
  displayTitle?: string;
  sourcePath?: string;
  sourceMediaId?: string;
  sourceFolderGrant?: string;
  sourceFolderPath?: string;
    sourceFolderRootId?: string;
    sourceFolderEntryId?: string;
  sourceFileGrant?: string;
  sourceFileIdentity?: string;
  sourceHttpAuthKey?: string;
  sourceHttpAuthUser?: string;
  sourceHttpUserAgent?: string;
  startPositionMs?: CodegenTypes.Int32;
  sessionId?: string;
  preferredRate?: CodegenTypes.Double;
  preferredFit?: string;
  controlCommand?: string;
  episodeQueueJson?: string;
  episodeAccentColor?: string;
  touchGestures?: boolean;
  playerVisible?: boolean;
  portraitChrome?: boolean;
  portraitSettingsOpen?: boolean;
  reduceTransparency?: boolean;
  opaqueColor?: string;
  onPlaybackEvent?: CodegenTypes.DirectEventHandler<PlaybackEvent>;
}

export default codegenNativeComponent<NativeProps>(
  'OrvexVLCPlayer',
) as HostComponent<NativeProps>;
