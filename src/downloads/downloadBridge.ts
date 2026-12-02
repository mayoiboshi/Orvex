import {NativeEventEmitter, NativeModules} from 'react-native';

import type {
  DownloadEngineConfig,
  DownloadStateSnapshot,
  DownloadTaskSnapshot,
  ExtractorHint,
  TorrentParseResult,
} from './downloadTypes';

type ManagedDownloadsBookmark = {
  name: string;
  grant: string;
  path: string;
};

type NativeDownloadBridge = {
  getStateSnapshot: () => Promise<DownloadStateSnapshot>;
  addMagnet: (uri: string, title: string | null, sequential: boolean, metadataOnly: boolean) => Promise<DownloadTaskSnapshot>;
  addTorrentFile: (path: string, title: string | null, sequential: boolean, priorities: number[] | null) => Promise<DownloadTaskSnapshot>;
  parseTorrentFile: (path: string) => Promise<TorrentParseResult>;
  downloadRemoteTorrentFile: (url: string) => Promise<string>;
  pickTorrentFile: () => Promise<string | null>;
  addHttpDownload: (
    uri: string,
    title: string | null,
    headers: Record<string, string> | null,
    extractorHint: ExtractorHint | null,
  ) => Promise<DownloadTaskSnapshot>;
  addHlsDownload?: (
    uri: string,
    title: string | null,
    headers: Record<string, string> | null,
    extractorHint: ExtractorHint | null,
  ) => Promise<DownloadTaskSnapshot>;
  relinkHttpDownload: (
    taskId: string,
    newUrl: string,
    headers: Record<string, string> | null,
  ) => Promise<boolean>;
  pauseTask: (taskId: string) => Promise<boolean>;
  resumeTask: (taskId: string) => Promise<boolean>;
  removeTask: (taskId: string, deleteFiles: boolean) => Promise<boolean>;
  setFilePriorities: (taskId: string, priorities: number[]) => Promise<boolean>;
  setSequential: (taskId: string, enabled: boolean) => Promise<boolean>;
  setConfig: (cfg: DownloadEngineConfig) => Promise<DownloadStateSnapshot>;
  getManagedDownloadsPath: () => Promise<string>;
  ensureManagedDownloadsBookmark: () => Promise<ManagedDownloadsBookmark>;
  addListener?: (eventType: string) => void;
  removeListeners?: (count: number) => void;
};

const EMPTY_SNAPSHOT: DownloadStateSnapshot = {
  supported: false,
  tasks: [],
  config: {
    downloadLimitKbps: 0,
    uploadLimitKbps: 0,
    keepAwake: false,
    httpMaxSegments: 8,
  },
};

function nativeBridge(): NativeDownloadBridge | undefined {
  return NativeModules.OrvexDownloadBridge as NativeDownloadBridge | undefined;
}

export const downloadBridge = {
  isSupported(): boolean {
    return Boolean(nativeBridge());
  },

  async getStateSnapshot(): Promise<DownloadStateSnapshot> {
    const bridge = nativeBridge();
    if (!bridge) return EMPTY_SNAPSHOT;
    return bridge.getStateSnapshot();
  },

  async addMagnet(
    uri: string,
    options: {title?: string | null; sequential?: boolean; metadataOnly?: boolean} = {},
  ): Promise<DownloadTaskSnapshot> {
    const bridge = nativeBridge();
    if (!bridge) throw new Error('当前环境不支持原生磁力下载');
    return bridge.addMagnet(
      uri,
      options.title ?? null,
      Boolean(options.sequential),
      Boolean(options.metadataOnly),
    );
  },

  async addTorrentFile(
    path: string,
    options: {title?: string | null; sequential?: boolean; priorities?: number[] | null} = {},
  ): Promise<DownloadTaskSnapshot> {
    const bridge = nativeBridge();
    if (!bridge) throw new Error('当前环境不支持原生种子下载');
    return bridge.addTorrentFile(
      path,
      options.title ?? null,
      Boolean(options.sequential),
      options.priorities ?? null,
    );
  },

  async parseTorrentFile(path: string): Promise<TorrentParseResult> {
    const bridge = nativeBridge();
    if (!bridge) throw new Error('当前环境不支持解析种子文件');
    return bridge.parseTorrentFile(path);
  },

  async downloadRemoteTorrentFile(url: string): Promise<string> {
    const bridge = nativeBridge();
    if (!bridge) throw new Error('当前环境不支持拉取远程种子文件');
    return bridge.downloadRemoteTorrentFile(url);
  },

  async pickTorrentFile(): Promise<string | null> {
    const bridge = nativeBridge();
    if (!bridge) throw new Error('当前环境不支持选择本地种子文件');
    return bridge.pickTorrentFile();
  },

  async addHttpDownload(
    uri: string,
    titleOrOptions?: string | null | {
      title?: string | null;
      headers?: Record<string, string> | null;
      extractorHint?: ExtractorHint | null;
    },
  ): Promise<DownloadTaskSnapshot> {
    const bridge = nativeBridge();
    if (!bridge) throw new Error('当前环境不支持 HTTP 下载');
    const opts = typeof titleOrOptions === 'string' || titleOrOptions == null
      ? {title: titleOrOptions ?? null}
      : titleOrOptions;
    return bridge.addHttpDownload(
      uri,
      opts.title ?? null,
      opts.headers ?? null,
      opts.extractorHint ?? null,
    );
  },

  async addHlsDownload(
    uri: string,
    options: {
      title?: string | null;
      headers?: Record<string, string> | null;
      extractorHint?: ExtractorHint | null;
    } = {},
  ): Promise<DownloadTaskSnapshot> {
    const bridge = nativeBridge();
    if (!bridge || !bridge.addHlsDownload) throw new Error('当前环境不支持原生 HLS 下载');
    return bridge.addHlsDownload(
      uri,
      options.title ?? null,
      options.headers ?? null,
      options.extractorHint ?? null,
    );
  },

  async relinkHttpDownload(
    taskId: string,
    newUrl: string,
    options: {headers?: Record<string, string> | null} = {},
  ): Promise<boolean> {
    const bridge = nativeBridge();
    if (!bridge) throw new Error('当前环境不支持 Relink 续传');
    return bridge.relinkHttpDownload(taskId, newUrl, options.headers ?? null);
  },

  async pauseTask(taskId: string): Promise<boolean> {
    const bridge = nativeBridge();
    if (!bridge) return false;
    return bridge.pauseTask(taskId);
  },

  async resumeTask(taskId: string): Promise<boolean> {
    const bridge = nativeBridge();
    if (!bridge) return false;
    return bridge.resumeTask(taskId);
  },

  async removeTask(taskId: string, deleteFiles = false): Promise<boolean> {
    const bridge = nativeBridge();
    if (!bridge) return false;
    return bridge.removeTask(taskId, deleteFiles);
  },

  async setFilePriorities(taskId: string, priorities: number[]): Promise<boolean> {
    const bridge = nativeBridge();
    if (!bridge) return false;
    return bridge.setFilePriorities(taskId, priorities);
  },

  async setSequential(taskId: string, enabled: boolean): Promise<boolean> {
    const bridge = nativeBridge();
    if (!bridge) return false;
    return bridge.setSequential(taskId, enabled);
  },

  async setConfig(cfg: DownloadEngineConfig): Promise<DownloadStateSnapshot> {
    const bridge = nativeBridge();
    if (!bridge) return EMPTY_SNAPSHOT;
    return bridge.setConfig(cfg);
  },

  async getManagedDownloadsPath(): Promise<string> {
    const bridge = nativeBridge();
    if (!bridge) return '';
    return bridge.getManagedDownloadsPath();
  },

  async ensureManagedDownloadsBookmark(): Promise<ManagedDownloadsBookmark | null> {
    const bridge = nativeBridge();
    if (!bridge) return null;
    return bridge.ensureManagedDownloadsBookmark();
  },

  subscribeStateChange(handler: (snapshot: DownloadStateSnapshot) => void): () => void {
    const bridge = nativeBridge();
    if (!bridge) return () => undefined;
    const emitter = new NativeEventEmitter(bridge as never);
    const sub = emitter.addListener('onDownloadStateChange', payload => handler(payload as DownloadStateSnapshot));
    return () => sub.remove();
  },

  subscribeCompleted(handler: (task: DownloadTaskSnapshot) => void): () => void {
    const bridge = nativeBridge();
    if (!bridge) return () => undefined;
    const emitter = new NativeEventEmitter(bridge as never);
    const sub = emitter.addListener('onDownloadCompleted', payload => handler(payload as DownloadTaskSnapshot));
    return () => sub.remove();
  },
};
