import React from 'react';
import type {NativeSyntheticEvent, ViewProps} from 'react-native';

import NativeOrvexVLCPlayer, {
  type PlaybackEvent,
} from '../../specs/OrvexVLCPlayerNativeComponent';

export type {PlaybackEvent};

export function OrvexVLCPlayer(
  props: ViewProps & {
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
    startPositionMs?: number;
    sessionId?: string;
    preferredRate?: number;
    preferredFit?: 'full' | 'stretch' | 'fill';
    controlCommand?: string;
    episodeQueueJson?: string;
    episodeAccentColor?: string;
    touchGestures?: boolean;
    playerVisible?: boolean;
    portraitChrome?: boolean;
    portraitSettingsOpen?: boolean;
    reduceTransparency?: boolean;
    opaqueColor?: string;
    onPlaybackEvent?: (event: PlaybackEvent) => void;
  },
) {
  const {onPlaybackEvent, ...nativeProps} = props;
  return (
    <NativeOrvexVLCPlayer
      {...nativeProps}
      onPlaybackEvent={
        onPlaybackEvent
          ? (event: NativeSyntheticEvent<PlaybackEvent>) =>
              onPlaybackEvent(event.nativeEvent)
          : undefined
      }
    />
  );
}
