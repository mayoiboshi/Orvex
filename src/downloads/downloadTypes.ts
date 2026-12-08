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

export type DownloadKind = 'magnet' | 'torrent' | 'http' | 'hls';

export type DownloadState =
  | 'metadata'
  | 'queued'
  | 'downloading'
  | 'paused'
  | 'completed'
  | 'expired'
  | 'error';

export type DownloadEngineKind = 'local-libtorrent' | 'local-http' | 'local-hls' | 'remote-rpc';

export type ExtractorHint =
  | {
      extractorId: 'html-sniffer';
      pageUrl: string;
    }
  | {
      extractorId: 'openlist';
      backendId: string;
      remotePath: string;
    };

export type ExtractedMediaResult = {
  kind: 'http' | 'hls';
  uri: string;
  titleHint?: string;
  headers?: Record<string, string>;
  extractorHint: ExtractorHint;
};

export type RemoteBackendKind = 'aria2' | 'qbittorrent' | 'openlist' | 'thunder';

export type RemoteBackendConfig = {
  id: string;
  name: string;
  kind: RemoteBackendKind;
  baseUrl: string;
  username?: string;
  secret?: string;
  downloadDir?: string;
  enabled: boolean;
  /** OpenList offline download tool (e.g. `Thunder`, `ThunderBrowser`, `aria2`). */
  offlineTool?: string;
  /** OpenList pull transport mode (`proxy` uses `/p/...`, `direct` uses `raw_url`). */
  transportMode?: 'proxy' | 'direct';
};

export type OpenListEntry = {
  name: string;
  path: string;
  isDir: boolean;
  size: number;
  modified?: string;
};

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
  activeSegments?: number;
  totalSegments?: number;
  completedSegments?: number;
  headers?: Record<string, string>;
  extractorHint?: ExtractorHint;
  remoteBackendId?: string;
  remoteBackendName?: string;
  files: DownloadFileItem[];
  createdAtMs: number;
  updatedAtMs: number;
};

export type DownloadEngineConfig = {
  downloadLimitKbps: number;
  uploadLimitKbps: number;
  keepAwake: boolean;
  httpMaxSegments?: number;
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
      likelyWebPage?: boolean;
    }
  | {
      ok: false;
      error: string;
    };
