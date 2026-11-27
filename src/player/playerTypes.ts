import type {ImportedMedia} from '../media/libraryState';

export type PlayerPlaybackRequest = {
  media: ImportedMedia;
  positionMs: number;
  sessionId: string;
  queue?: ImportedMedia[];
  queueIndex?: number;
  queueKind?: 'folder-directory' | 'collection';
};

export type PlayerMiniTransportRequest = {
  id: number;
  sessionId: string;
  playing: boolean;
};

export type PlayerTracksSnapshot = {
  audio: {id: number; name: string}[];
  subtitles: {id: number; name: string}[];
  selectedAudio: number;
  selectedSubtitle: number;
  defaultAudio: number;
  defaultSubtitle: number;
  audioReady: boolean;
  subtitleReady: boolean;
  audioDefaultReady: boolean;
  subtitleDefaultReady: boolean;
};
