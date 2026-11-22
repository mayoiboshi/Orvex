import React, {useEffect, useState} from 'react';
import type {NativeSyntheticEvent, ViewProps} from 'react-native';

import NativeOrvexThumbnail, {
  type ThumbnailEvent,
} from '../../specs/OrvexThumbnailNativeComponent';

export function OrvexThumbnail({
  mediaId,
  relativePath,
  fileGrant,
  fileIdentity,
  folderGrant,
  folderPath,
  visible,
  onThumbnailReady,
  ...viewProps
}: ViewProps & {
  mediaId: string;
  relativePath: string;
  fileGrant?: string;
  fileIdentity?: string;
  folderGrant?: string;
  folderPath?: string;
  visible: boolean;
  onThumbnailReady?: (mediaId: string) => void;
}) {
  const [readyMediaId, setReadyMediaId] = useState<string | null>(null);
  useEffect(() => {
    if (!visible) setReadyMediaId(null);
  }, [visible, mediaId]);
  return (
    <NativeOrvexThumbnail
      {...viewProps}
      mediaId={mediaId}
      relativePath={relativePath}
      fileGrant={fileGrant}
      fileIdentity={fileIdentity}
      folderGrant={folderGrant}
      folderPath={folderPath}
      visible={visible}
      onThumbnailReady={
        onThumbnailReady
          ? (event: NativeSyntheticEvent<ThumbnailEvent>) => {
              setReadyMediaId(event.nativeEvent.mediaId);
              onThumbnailReady(event.nativeEvent.mediaId);
            }
          : event => setReadyMediaId(event.nativeEvent.mediaId)
      }
      testID={`thumbnail-${mediaId}-${readyMediaId === mediaId ? 'ready' : 'pending'}-${visible ? 'visible' : 'hidden'}`}
    />
  );
}
