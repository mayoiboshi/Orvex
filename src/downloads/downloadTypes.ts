export type SearchProtocol = 'rss' | 'torznab' | 'custom-json';

export type JsonSelectorConfig = {
  itemsPath: string;
  titlePath: string;
  downloadUrlPath: string;
  magnetUrlPath?: string;
  pageUrlPath?: string;
  sizePath?: string;
  seedersPath?: string;
  leechersPath?: string;
  publishedAtPath?: string;
  infoHashPath?: string;
};

export type SearchSourceConfig = {
  id: string;
  name: string;
  protocol: SearchProtocol;
  urlTemplate: string;
  apiKey?: string;
  enabled: boolean;
  builtin?: boolean;
  jsonConfig?: JsonSelectorConfig;
};

export type SearchResultItem = {
  id: string;
  sourceId: string;
  sourceName: string;
  title: string;
  fansub?: string;
  resolution?: string;
  downloadUrl: string;
  downloadKind: 'magnet' | 'torrent' | 'http';
  infoHash?: string;
  sizeBytes?: number;
  seeders?: number;
  leechers?: number;
  publishedAtMs?: number;
  pageUrl?: string;
};

export type SearchSourceStatus = {
  sourceId: string;
  sourceName: string;
  ok: boolean;
  count: number;
  error?: string;
};

export type SearchSortMode = 'default' | 'seeders' | 'newest' | 'size';

export type DownloadKind = 'magnet' | 'torrent' | 'http';

export type DownloadState =
  | 'metadata'
  | 'queued'
  | 'downloading'
  | 'paused'
  | 'completed'
  | 'expired'
  | 'error';

export type DownloadEngineKind = 'local-libtorrent' | 'local-http' | 'remote-rpc';

export type DownloadFileItem = {
  index: number;
  path: string;
  size: number;
  progress: number;
  priority: number;
  isVideo: boolean;
  isSideFile: boolean;
};

export type DownloadTaskSnapshot = {
  taskId: string;
  engineKind: DownloadEngineKind;
  kind: DownloadKind;
  title: string;
  sourceURI: string;
  infoHash?: string;
  savePath: string;
  partPath?: string;
  state: DownloadState;
  progress: number;
  totalBytes: number;
  downloadedBytes: number;
  downloadRateBps: number;
  uploadRateBps: number;
  numPeers: number;
  numSeeds: number;
  hasMetadata: boolean;
  sequential: boolean;
  keepAwake: boolean;
  errorMessage?: string;
  etag?: string;
  files: DownloadFileItem[];
  createdAtMs: number;
  updatedAtMs: number;
};

export type DownloadEngineConfig = {
  downloadLimitKbps: number;
  uploadLimitKbps: number;
  keepAwake: boolean;
};

export type DownloadStateSnapshot = {
  supported: boolean;
  tasks: DownloadTaskSnapshot[];
  config: DownloadEngineConfig;
};

export type TorrentParseResult = {
  name: string;
  infoHash: string;
  totalSize: number;
  files: DownloadFileItem[];
};

export type ManualLinkParseResult =
  | {
      ok: true;
      kind: DownloadKind;
      uri: string;
      infoHash?: string;
      titleHint?: string;
    }
  | {
      ok: false;
      error: string;
    };
