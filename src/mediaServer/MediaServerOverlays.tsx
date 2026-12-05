import React from 'react';
import type {ImportedMedia} from '../media/libraryState';
import {ErrorBoundary} from '../ui/ErrorBoundary';
import {MediaServerModal} from './MediaServerModal';
import type {RemoteMediaItem} from './mediaServerTypes';
import {RemoteWorkDetailModal} from './RemoteWorkDetailModal';
import type {MediaServersController} from './useMediaServers';

type Props = {
  mediaServers: MediaServersController;
  modalVisible: boolean;
  onCloseModal: () => void;
  selectedItem: RemoteMediaItem | null;
  onCloseItem: () => void;
  onPlayRemote: (
    media: ImportedMedia,
    positionMs: number,
    queue?: ImportedMedia[],
    queueIndex?: number,
  ) => void;
  dark: boolean;
  foreground: string;
  secondary: string;
  accent: string;
};

export function MediaServerOverlays({
  mediaServers,
  modalVisible,
  onCloseModal,
  selectedItem,
  onCloseItem,
  onPlayRemote,
  dark,
  foreground,
  secondary,
  accent,
}: Props) {
  return (
    <>
      <ErrorBoundary dark={dark} title="媒体服务器面板遇到问题" actionLabel="关闭" onRecover={onCloseModal}>
        <MediaServerModal
          visible={modalVisible}
          controller={mediaServers}
          dark={dark}
          foreground={foreground}
          secondary={secondary}
          accent={accent}
          onClose={onCloseModal}
        />
      </ErrorBoundary>
      <ErrorBoundary dark={dark} title="远端详情遇到问题" actionLabel="关闭" onRecover={onCloseItem}>
        <RemoteWorkDetailModal
          visible={selectedItem !== null}
          item={selectedItem}
          server={mediaServers.servers.find(s => s.id === selectedItem?.serverId) ?? null}
          client={mediaServers.client}
          dark={dark}
          foreground={foreground}
          secondary={secondary}
          accent={accent}
          onClose={onCloseItem}
          onPlayRemote={onPlayRemote}
        />
      </ErrorBoundary>
    </>
  );
}
