import {ThunderClient} from '../mediaServer/thunderClient';
import type {
  DownloadState,
  DownloadTaskSnapshot,
  OpenListEntry,
  RemoteBackendConfig,
} from './downloadTypes';

const RPC_TIMEOUT_MS = 9000;

function toThunderServerProxy(backend: RemoteBackendConfig) {
  return {
    id: backend.id,
    name: backend.name,
    baseUrl: backend.baseUrl,
    accessToken: backend.secret,
  };
}

async function fetchWithTimeout(
  url: string,
  init: RequestInit,
  fetchImpl: typeof fetch = fetch,
): Promise<Response> {
  const controller = typeof AbortController !== 'undefined' ? new AbortController() : null;
  const timer = controller ? setTimeout(() => controller.abort(), RPC_TIMEOUT_MS) : null;
  try {
    return await fetchImpl(url, {
      ...init,
      ...(controller ? {signal: controller.signal} : {}),
    });
  } finally {
    if (timer) clearTimeout(timer);
  }
}

function aria2Endpoint(baseUrl: string): string {
  const clean = baseUrl.replace(/\/+$/, '');
  return clean.endsWith('/jsonrpc') ? clean : `${clean}/jsonrpc`;
}

async function callAria2Rpc<T>(
  backend: RemoteBackendConfig,
  method: string,
  params: unknown[] = [],
  fetchImpl: typeof fetch = fetch,
): Promise<T> {
  const fullParams = backend.secret ? [`token:${backend.secret}`, ...params] : params;
  const res = await fetchWithTimeout(
    aria2Endpoint(backend.baseUrl),
    {
      method: 'POST',
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({jsonrpc: '2.0', id: `orvex-${Date.now()}`, method, params: fullParams}),
    },
    fetchImpl,
  );
  if (!res.ok) throw new Error(`aria2 HTTP ${res.status}`);
  const payload = (await res.json()) as {result?: T; error?: {message?: string}};
  if (payload.error) throw new Error(payload.error.message || 'aria2 RPC 返回异常');
  return payload.result as T;
}

type Aria2RawTask = {
  gid: string;
  status: string;
  totalLength?: string;
  completedLength?: string;
  downloadSpeed?: string;
  uploadSpeed?: string;
  connections?: string;
  numSeeders?: string;
  errorMessage?: string;
  dir?: string;
  bittorrent?: {info?: {name?: string}};
  infoHash?: string;
  files?: Array<{path?: string; uris?: Array<{uri?: string}>}>;
};

function mapAria2Status(status: string): DownloadState {
  switch (status) {
    case 'active': return 'downloading';
    case 'waiting': return 'queued';
    case 'paused': return 'paused';
    case 'complete': return 'completed';
    case 'error': return 'error';
    default: return 'paused';
  }
}

function mapAria2Task(backend: RemoteBackendConfig, raw: Aria2RawTask): DownloadTaskSnapshot {
  const totalBytes = Number(raw.totalLength ?? 0) || 0;
  const downloadedBytes = Number(raw.completedLength ?? 0) || 0;
  const filePath = raw.files?.[0]?.path || '';
  const fallbackUri = raw.files?.[0]?.uris?.[0]?.uri || '';
  const title = raw.bittorrent?.info?.name ||
    filePath.split('/').filter(Boolean).pop() ||
    fallbackUri.split('/').filter(Boolean).pop() ||
    `aria2 #${raw.gid}`;
  const now = Date.now();
  return {
    taskId: `remote:${backend.id}:aria2:${raw.gid}`,
    engineKind: 'remote-rpc',
    kind: raw.bittorrent || raw.infoHash ? 'magnet' : 'http',
    title,
    sourceURI: fallbackUri || raw.gid,
    ...(raw.infoHash ? {infoHash: raw.infoHash} : {}),
    savePath: filePath || raw.dir || '',
    state: mapAria2Status(raw.status),
    progress: totalBytes > 0 ? Math.min(1, Math.max(0, downloadedBytes / totalBytes)) : 0,
    totalBytes,
    downloadedBytes,
    downloadRateBps: Number(raw.downloadSpeed ?? 0) || 0,
    uploadRateBps: Number(raw.uploadSpeed ?? 0) || 0,
    numPeers: Number(raw.connections ?? 0) || 0,
    numSeeds: Number(raw.numSeeders ?? 0) || 0,
    hasMetadata: true,
    sequential: false,
    keepAwake: false,
    ...(raw.errorMessage ? {errorMessage: raw.errorMessage} : {}),
    remoteBackendId: backend.id,
    remoteBackendName: backend.name,
    files: [],
    createdAtMs: now,
    updatedAtMs: now,
  };
}

async function ensureQbitSession(backend: RemoteBackendConfig, fetchImpl: typeof fetch = fetch): Promise<void> {
  if (!backend.username && !backend.secret) return;
  const body = `username=${encodeURIComponent(backend.username ?? '')}&password=${encodeURIComponent(backend.secret ?? '')}`;
  const res = await fetchWithTimeout(
    `${backend.baseUrl.replace(/\/+$/, '')}/api/v2/auth/login`,
    {
      method: 'POST',
      headers: {'Content-Type': 'application/x-www-form-urlencoded'},
      body,
      credentials: 'include',
    },
    fetchImpl,
  );
  if (!res.ok) throw new Error(`qBittorrent 登录失败（HTTP ${res.status}）`);
  const txt = await res.text();
  if (txt.trim().toLowerCase() === 'fails.') {
    throw new Error('qBittorrent 用户名或密码错误');
  }
}

type QbitRawTorrent = {
  hash: string;
  name: string;
  state: string;
  size: number;
  completed: number;
  progress: number;
  dlspeed: number;
  upspeed: number;
  num_leechs: number;
  num_seeds: number;
  save_path?: string;
  magnet_uri?: string;
  seq_dl?: boolean;
};

function mapQbitState(state: string): DownloadState {
  if (state === 'metaDL') return 'metadata';
  if (state === 'downloading' || state === 'forcedDL' || state === 'allocating') return 'downloading';
  if (state === 'stalledDL' || state === 'queuedDL' || state === 'checkingDL' || state === 'checkingResumeData') return 'queued';
  if (state === 'pausedDL' || state === 'stoppedDL' || state === 'pausedUP' || state === 'stoppedUP') return 'paused';
  if (state === 'uploading' || state === 'stalledUP' || state === 'forcedUP' || state === 'queuedUP') return 'completed';
  if (state === 'error' || state === 'missingFiles') return 'error';
  return 'paused';
}

function mapQbitTask(backend: RemoteBackendConfig, raw: QbitRawTorrent): DownloadTaskSnapshot {
  const now = Date.now();
  return {
    taskId: `remote:${backend.id}:qbit:${raw.hash}`,
    engineKind: 'remote-rpc',
    kind: 'magnet',
    title: raw.name || raw.hash,
    sourceURI: raw.magnet_uri || raw.hash,
    infoHash: raw.hash,
    savePath: raw.save_path || '',
    state: mapQbitState(raw.state),
    progress: Math.min(1, Math.max(0, raw.progress ?? 0)),
    totalBytes: raw.size ?? 0,
    downloadedBytes: raw.completed ?? 0,
    downloadRateBps: raw.dlspeed ?? 0,
    uploadRateBps: raw.upspeed ?? 0,
    numPeers: raw.num_leechs ?? 0,
    numSeeds: raw.num_seeds ?? 0,
    hasMetadata: raw.state !== 'metaDL',
    sequential: Boolean(raw.seq_dl),
    keepAwake: false,
    remoteBackendId: backend.id,
    remoteBackendName: backend.name,
    files: [],
    createdAtMs: now,
    updatedAtMs: now,
  };
}

async function resolveOpenListToken(backend: RemoteBackendConfig, fetchImpl: typeof fetch = fetch): Promise<string | undefined> {
  if (!backend.username) return backend.secret;
  if (!backend.secret) {
    throw new Error('OpenList 密码登录模式缺少密码');
  }
  const res = await fetchWithTimeout(
    `${backend.baseUrl.replace(/\/+$/, '')}/api/auth/login`,
    {
      method: 'POST',
      headers: {'Content-Type': 'application/json'},
      body: JSON.stringify({username: backend.username, password: backend.secret}),
    },
    fetchImpl,
  );
  if (!res.ok) {
    throw new Error(`OpenList 登录失败（HTTP ${res.status}）`);
  }
  const payload = (await res.json()) as {code?: number; message?: string; data?: {token?: string}};
  if (payload.code !== 200 || !payload.data?.token) {
    throw new Error(payload.message || 'OpenList 用户名或密码错误');
  }
  return payload.data.token;
}

/** Percent-encode each path segment while preserving `/` delimiters for OpenList `/p/...` URLs. */
export function encodeOpenListPath(path: string): string {
  const segments = path
    .replace(/\\/g, '/')
    .split('/')
    .filter(seg => seg.length > 0 && seg !== '.' && seg !== '..');
  return segments.length === 0 ? '/' : `/${segments.map(seg => encodeURIComponent(seg)).join('/')}`;
}

/** Construct an OpenList server-proxied stream/download URL (`/p<encodedPath>?sign=...`). */
export function buildOpenListProxyUrl(baseUrl: string, path: string, sign?: string): string {
  const cleanBase = baseUrl.replace(/\/+$/, '');
  const encodedPath = encodeOpenListPath(path);
  const query = sign && sign.trim() ? `?sign=${encodeURIComponent(sign.trim())}` : '';
  return `${cleanBase}/p${encodedPath}${query}`;
}

function sanitizeHttpHeadersObject(raw: unknown): Record<string, string> | undefined {
  // OpenList `/api/fs/get` returns `data.header` as a directory Markdown string (`string`), not HTTP headers.
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return undefined;
  const out: Record<string, string> = {};
  for (const [k, v] of Object.entries(raw as Record<string, unknown>)) {
    if (typeof v === 'string' && v.trim()) {
      out[k] = v;
    }
  }
  return Object.keys(out).length > 0 ? out : undefined;
}

/** Query `/api/public/offline_download_tools` to discover enabled offline downloaders (e.g. Thunder, aria2). */
export async function listOpenListOfflineTools(
  backend: RemoteBackendConfig,
  targetPath = '/',
  fetchImpl: typeof fetch = fetch,
): Promise<string[]> {
  const cleanBase = backend.baseUrl.replace(/\/+$/, '');
  const normalized = targetPath.startsWith('/') ? targetPath : `/${targetPath}`;
  let token: string | undefined;
  try {
    token = await resolveOpenListToken(backend, fetchImpl);
  } catch {
    token = undefined;
  }
  const url = `${cleanBase}/api/public/offline_download_tools?path=${encodeURIComponent(normalized)}`;
  const res = await fetchWithTimeout(
    url,
    {
      method: 'GET',
      headers: {...(token ? {Authorization: token} : {})},
    },
    fetchImpl,
  );
  if (!res.ok) {
    throw new Error(`查询离线工具失败（HTTP ${res.status}）`);
  }
  const payload = (await res.json()) as {code?: number; message?: string; data?: unknown};
  if (payload.code && payload.code !== 200) {
    throw new Error(payload.message || 'OpenList 拒绝返回离线工具列表');
  }
  if (!Array.isArray(payload.data)) return [];
  const seen = new Set<string>();
  const tools: string[] = [];
  for (const item of payload.data) {
    if (typeof item !== 'string') continue;
    const trimmed = item.trim();
    if (!trimmed || seen.has(trimmed)) continue;
    seen.add(trimmed);
    tools.push(trimmed);
  }
  return tools;
}

function pickPreferredOpenListOfflineTool(tools: string[]): string {
  const preferredOrder = ['Thunder', 'ThunderBrowser', 'ThunderX', '115 Cloud', '115 Open', 'PikPak', 'aria2'];
  for (const preferred of preferredOrder) {
    const matched = tools.find(t => t.toLowerCase() === preferred.toLowerCase());
    if (matched) return matched;
  }
  return tools[0] || 'aria2';
}

export async function testRemoteBackendConnection(
  backend: RemoteBackendConfig,
  fetchImpl: typeof fetch = fetch,
): Promise<string> {
  if (backend.kind === 'aria2') {
    const info = await callAria2Rpc<{version?: string}>(backend, 'aria2.getVersion', [], fetchImpl);
    return `aria2 ${info?.version ?? '已连接'}`;
  }
  if (backend.kind === 'qbittorrent') {
    await ensureQbitSession(backend, fetchImpl);
    const res = await fetchWithTimeout(
      `${backend.baseUrl.replace(/\/+$/, '')}/api/v2/app/version`,
      {method: 'GET', credentials: 'include'},
      fetchImpl,
    );
    if (!res.ok) throw new Error(`qBittorrent 版本查询失败（HTTP ${res.status}）`);
    return `qBittorrent ${(await res.text()).trim()}`;
  }
  if (backend.kind === 'thunder') {
    const thunder = new ThunderClient({fetcher: fetchImpl});
    const res = await thunder.testConnection(toThunderServerProxy(backend));
    return `迅雷云盘已授权（${res.serverName}）`;
  }
  const token = await resolveOpenListToken(backend, fetchImpl);
  const res = await fetchWithTimeout(
    `${backend.baseUrl.replace(/\/+$/, '')}/api/fs/list`,
    {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...(token ? {Authorization: token} : {}),
      },
      body: JSON.stringify({path: '/', page: 1, per_page: 20, refresh: false}),
    },
    fetchImpl,
  );
  if (!res.ok) throw new Error(`OpenList 连接失败（HTTP ${res.status}）`);
  const payload = (await res.json()) as {code?: number; message?: string};
  if (payload.code && payload.code !== 200) throw new Error(payload.message || 'OpenList 鉴权失败');
  return 'OpenList 已连接';
}

export async function listOpenListDirectory(
  backend: RemoteBackendConfig,
  path: string,
  fetchImpl: typeof fetch = fetch,
): Promise<OpenListEntry[]> {
  const token = await resolveOpenListToken(backend, fetchImpl);
  const normalized = path.startsWith('/') ? path : `/${path}`;
  const res = await fetchWithTimeout(
    `${backend.baseUrl.replace(/\/+$/, '')}/api/fs/list`,
    {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...(token ? {Authorization: token} : {}),
      },
      body: JSON.stringify({path: normalized, page: 1, per_page: 200, refresh: false}),
    },
    fetchImpl,
  );
  if (!res.ok) throw new Error(`读取目录失败（HTTP ${res.status}）`);
  const payload = (await res.json()) as {
    code?: number;
    message?: string;
    data?: {content?: Array<{name: string; is_dir: boolean; size: number; modified?: string}>};
  };
  if (payload.code && payload.code !== 200) {
    throw new Error(payload.message || 'OpenList 返回错误');
  }
  const content = payload.data?.content ?? [];
  const baseDir = normalized === '/' ? '' : normalized.replace(/\/+$/, '');
  return content.map(item => ({
    name: item.name,
    path: `${baseDir}/${item.name}`,
    isDir: Boolean(item.is_dir),
    size: item.size ?? 0,
    ...(item.modified ? {modified: item.modified} : {}),
  }));
}

export async function getOpenListFileDirectUrl(
  backend: RemoteBackendConfig,
  path: string,
  fetchImpl: typeof fetch = fetch,
): Promise<{
  name: string;
  size: number;
  rawUrl: string;
  proxyUrl?: string;
  directRawUrl?: string;
  sign?: string;
  isProxyUrl?: boolean;
  headers?: Record<string, string>;
}> {
  const token = await resolveOpenListToken(backend, fetchImpl);
  const normalized = path.startsWith('/') ? path : `/${path}`;
  const cleanBase = backend.baseUrl.replace(/\/+$/, '');
  const res = await fetchWithTimeout(
    `${cleanBase}/api/fs/get`,
    {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...(token ? {Authorization: token} : {}),
      },
      body: JSON.stringify({path: normalized}),
    },
    fetchImpl,
  );
  if (!res.ok) throw new Error(`获取直链失败（HTTP ${res.status}）`);
  const payload = (await res.json()) as {
    code?: number;
    message?: string;
    data?: {name?: string; size?: number; raw_url?: string; sign?: string; header?: unknown};
  };
  if (payload.code && payload.code !== 200) {
    throw new Error(payload.message || 'OpenList 拒绝返回直链');
  }
  const directRawUrl = typeof payload.data?.raw_url === 'string' ? payload.data.raw_url.trim() : '';
  const sign = typeof payload.data?.sign === 'string' && payload.data.sign.trim() ? payload.data.sign.trim() : undefined;
  const rawAlreadyProxy = directRawUrl.startsWith(`${cleanBase}/p/`);
  const proxyUrl = rawAlreadyProxy
    ? directRawUrl
    : buildOpenListProxyUrl(cleanBase, normalized, sign);
  const useProxy = backend.transportMode === 'proxy' || !directRawUrl;
  const chosenUrl = useProxy ? proxyUrl : directRawUrl;
  if (!chosenUrl) throw new Error('OpenList 未返回有效 raw_url');
  const safeHeaders = useProxy && !rawAlreadyProxy ? undefined : sanitizeHttpHeadersObject(payload.data?.header);
  return {
    name: payload.data?.name || normalized.split('/').pop() || 'video.mp4',
    size: payload.data?.size ?? 0,
    rawUrl: chosenUrl,
    proxyUrl,
    ...(directRawUrl ? {directRawUrl} : {}),
    ...(sign ? {sign} : {}),
    isProxyUrl: useProxy || rawAlreadyProxy,
    ...(safeHeaders ? {headers: safeHeaders} : {}),
  };
}

type OpenListRawTask = {
  id?: string;
  tid?: string;
  name?: string;
  state?: number;
  status?: string;
  progress?: number;
  error?: string;
  total?: number;
};

function mapOpenListState(raw: OpenListRawTask): DownloadState {
  // OpenList task states: 0=Pending, 1=Running, 2=Succeeded, 3=Canceling, 4=Canceled, 5=Errored
  if (raw.state === 2) return 'completed';
  if (raw.state === 5) return 'error';
  if (raw.state === 4 || raw.state === 3) return 'paused';
  if (raw.state === 0) return 'queued';
  if (raw.state === 1) return 'downloading';
  const lower = (raw.status ?? '').toLowerCase();
  if (lower.includes('success') || lower.includes('complete')) return 'completed';
  if (lower.includes('err') || lower.includes('fail')) return 'error';
  return 'downloading';
}

function mapOpenListTask(backend: RemoteBackendConfig, raw: OpenListRawTask): DownloadTaskSnapshot | null {
  const tid = (raw.tid ?? raw.id ?? '').trim();
  if (!tid) return null;
  const now = Date.now();
  const state = mapOpenListState(raw);
  const progressRaw = typeof raw.progress === 'number' && Number.isFinite(raw.progress) ? raw.progress : 0;
  const progress = progressRaw > 1 ? Math.min(1, progressRaw / 100) : Math.max(0, Math.min(1, progressRaw));
  const totalBytes = typeof raw.total === 'number' && Number.isFinite(raw.total) ? Math.max(0, raw.total) : 0;
  return {
    taskId: `remote:${backend.id}:openlist:${tid}`,
    engineKind: 'remote-rpc',
    kind: 'http',
    title: raw.name?.trim() || `OpenList #${tid}`,
    sourceURI: tid,
    savePath: backend.downloadDir || '/',
    state,
    progress: state === 'completed' ? 1 : progress,
    totalBytes,
    downloadedBytes: Math.round(totalBytes * (state === 'completed' ? 1 : progress)),
    downloadRateBps: 0,
    uploadRateBps: 0,
    numPeers: 0,
    numSeeds: 0,
    hasMetadata: true,
    sequential: false,
    keepAwake: false,
    ...(raw.error ? {errorMessage: raw.error} : {}),
    remoteBackendId: backend.id,
    remoteBackendName: backend.name,
    files: [],
    createdAtMs: now,
    updatedAtMs: now,
  };
}

export async function addRemoteBackendTask(
  backend: RemoteBackendConfig,
  uri: string,
  fetchImpl: typeof fetch = fetch,
): Promise<string | undefined> {
  if (backend.kind === 'aria2') {
    const opts = backend.downloadDir ? [{dir: backend.downloadDir}] : [];
    const gid = await callAria2Rpc<string>(backend, 'aria2.addUri', [[uri], ...opts], fetchImpl);
    return typeof gid === 'string' && gid.trim() ? gid.trim() : undefined;
  }
  if (backend.kind === 'qbittorrent') {
    await ensureQbitSession(backend, fetchImpl);
    const bodyParts = [`urls=${encodeURIComponent(uri)}`];
    if (backend.downloadDir) bodyParts.push(`savepath=${encodeURIComponent(backend.downloadDir)}`);
    const res = await fetchWithTimeout(
      `${backend.baseUrl.replace(/\/+$/, '')}/api/v2/torrents/add`,
      {
        method: 'POST',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: bodyParts.join('&'),
        credentials: 'include',
      },
      fetchImpl,
    );
    if (!res.ok) throw new Error(`qBittorrent 添加任务失败（HTTP ${res.status}）`);
    return undefined;
  }
  if (backend.kind === 'thunder') {
    const thunder = new ThunderClient({fetcher: fetchImpl});
    return thunder.addOfflineTask(toThunderServerProxy(backend), uri);
  }

  const token = await resolveOpenListToken(backend, fetchImpl);
  const targetDir = backend.downloadDir || '/';
  let selectedTool = backend.offlineTool?.trim() ?? '';
  if (!selectedTool) {
    try {
      const detected = await listOpenListOfflineTools(backend, targetDir, fetchImpl);
      selectedTool = pickPreferredOpenListOfflineTool(detected);
    } catch {
      selectedTool = 'aria2';
    }
  }
  const res = await fetchWithTimeout(
    `${backend.baseUrl.replace(/\/+$/, '')}/api/fs/add_offline_download`,
    {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        ...(token ? {Authorization: token} : {}),
      },
      body: JSON.stringify({
        urls: [uri],
        path: targetDir,
        tool: selectedTool,
      }),
    },
    fetchImpl,
  );
  if (!res.ok) throw new Error(`OpenList 推送离线失败（HTTP ${res.status}）`);
  const payload = (await res.json()) as {
    code?: number;
    message?: string;
    data?: {tasks?: Array<{id?: string; tid?: string}>; tid?: string};
  };
  if (payload.code && payload.code !== 200) {
    throw new Error(payload.message || 'OpenList 离线任务创建失败');
  }
  const firstTid = payload.data?.tasks?.[0]?.tid ?? payload.data?.tasks?.[0]?.id ?? payload.data?.tid;
  return firstTid?.trim() || undefined;
}

export async function listRemoteBackendTasks(
  backend: RemoteBackendConfig,
  fetchImpl: typeof fetch = fetch,
): Promise<DownloadTaskSnapshot[]> {
  if (backend.kind === 'aria2') {
    const [active, waiting, stopped] = await Promise.all([
      callAria2Rpc<Aria2RawTask[]>(backend, 'aria2.tellActive', [], fetchImpl),
      callAria2Rpc<Aria2RawTask[]>(backend, 'aria2.tellWaiting', [0, 30], fetchImpl),
      callAria2Rpc<Aria2RawTask[]>(backend, 'aria2.tellStopped', [0, 20], fetchImpl),
    ]);
    return [...(active ?? []), ...(waiting ?? []), ...(stopped ?? [])].map(item => mapAria2Task(backend, item));
  }
  if (backend.kind === 'qbittorrent') {
    await ensureQbitSession(backend, fetchImpl);
    const res = await fetchWithTimeout(
      `${backend.baseUrl.replace(/\/+$/, '')}/api/v2/torrents/info?sort=added_on&reverse=true`,
      {method: 'GET', credentials: 'include'},
      fetchImpl,
    );
    if (!res.ok) throw new Error(`qBittorrent 列表拉取失败（HTTP ${res.status}）`);
    const list = (await res.json()) as QbitRawTorrent[];
    return (Array.isArray(list) ? list : []).slice(0, 60).map(row => mapQbitTask(backend, row));
  }
  if (backend.kind === 'thunder') {
    const thunder = new ThunderClient({fetcher: fetchImpl});
    return thunder.listOfflineTasks(toThunderServerProxy(backend));
  }

  const token = await resolveOpenListToken(backend, fetchImpl);
  const base = backend.baseUrl.replace(/\/+$/, '');
  const [undoneRes, doneRes] = await Promise.all([
    fetchWithTimeout(`${base}/api/admin/task/offline_download/undone`, {
      method: 'GET',
      headers: {...(token ? {Authorization: token} : {})},
    }, fetchImpl),
    fetchWithTimeout(`${base}/api/admin/task/offline_download/done`, {
      method: 'GET',
      headers: {...(token ? {Authorization: token} : {})},
    }, fetchImpl),
  ]);
  const rows: DownloadTaskSnapshot[] = [];
  for (const res of [undoneRes, doneRes]) {
    if (!res.ok) {
      if (res.status === 401 || res.status === 403) {
        throw new Error('OpenList 需要管理员权限才能查询离线任务列表');
      }
      continue;
    }
    const payload = (await res.json()) as {code?: number; data?: OpenListRawTask[]};
    if (payload.code && payload.code !== 200) continue;
    for (const raw of payload.data ?? []) {
      const mapped = mapOpenListTask(backend, raw);
      if (mapped) rows.push(mapped);
    }
  }
  return rows;
}

export async function controlRemoteBackendTask(
  backend: RemoteBackendConfig,
  rawId: string,
  action: 'pause' | 'resume' | 'remove',
  deleteFiles = false,
  fetchImpl: typeof fetch = fetch,
): Promise<void> {
  if (backend.kind === 'aria2') {
    if (action === 'remove') {
      if (deleteFiles) {
        throw new Error('aria2 远程 RPC 仅支持移除任务记录，不支持删除磁盘文件');
      }
      let removedActive = false;
      try {
        await callAria2Rpc(backend, 'aria2.forceRemove', [rawId], fetchImpl);
        removedActive = true;
      } catch {
        // Task may already be stopped/completed in tellStopped.
      }
      try {
        await callAria2Rpc(backend, 'aria2.removeDownloadResult', [rawId], fetchImpl);
      } catch (err) {
        if (!removedActive) throw err;
      }
      return;
    }
    const method = action === 'pause' ? 'aria2.forcePause' : 'aria2.unpause';
    await callAria2Rpc(backend, method, [rawId], fetchImpl);
    return;
  }
  if (backend.kind === 'qbittorrent') {
    await ensureQbitSession(backend, fetchImpl);
    const base = backend.baseUrl.replace(/\/+$/, '');
    if (action === 'remove') {
      const res = await fetchWithTimeout(
        `${base}/api/v2/torrents/delete`,
        {
          method: 'POST',
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: `hashes=${encodeURIComponent(rawId)}&deleteFiles=${deleteFiles ? 'true' : 'false'}`,
          credentials: 'include',
        },
        fetchImpl,
      );
      if (!res.ok) throw new Error(`qBittorrent 删除任务失败（HTTP ${res.status}）`);
      return;
    }
    const primary = action === 'pause' ? 'stop' : 'start';
    const fallback = action === 'pause' ? 'pause' : 'resume';
    const res = await fetchWithTimeout(
      `${base}/api/v2/torrents/${primary}`,
      {
        method: 'POST',
        headers: {'Content-Type': 'application/x-www-form-urlencoded'},
        body: `hashes=${encodeURIComponent(rawId)}`,
        credentials: 'include',
      },
      fetchImpl,
    );
    if (res.status === 404) {
      const fbRes = await fetchWithTimeout(
        `${base}/api/v2/torrents/${fallback}`,
        {
          method: 'POST',
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: `hashes=${encodeURIComponent(rawId)}`,
          credentials: 'include',
        },
        fetchImpl,
      );
      if (!fbRes.ok) throw new Error(`qBittorrent 操作失败（HTTP ${fbRes.status}）`);
      return;
    }
    if (!res.ok) throw new Error(`qBittorrent 操作失败（HTTP ${res.status}）`);
    return;
  }
  if (backend.kind === 'thunder') {
    if (action !== 'remove') {
      throw new Error('迅雷云离线任务暂不支持暂停/恢复，仅支持移除');
    }
    const thunder = new ThunderClient({fetcher: fetchImpl});
    await thunder.deleteOfflineTask(toThunderServerProxy(backend), rawId, deleteFiles);
    return;
  }

  if (action === 'remove' && deleteFiles) {
    throw new Error('OpenList 离线队列仅支持取消/清除记录');
  }
  const token = await resolveOpenListToken(backend, fetchImpl);
  const base = backend.baseUrl.replace(/\/+$/, '');
  const op = action === 'pause' ? 'cancel' : action === 'resume' ? 'retry' : 'delete';
  const res = await fetchWithTimeout(
    `${base}/api/admin/task/offline_download/${op}?tid=${encodeURIComponent(rawId)}`,
    {
      method: 'POST',
      headers: {...(token ? {Authorization: token} : {})},
    },
    fetchImpl,
  );
  if (!res.ok) throw new Error(`OpenList 任务操作失败（HTTP ${res.status}）`);
  const payload = (await res.json()) as {code?: number; message?: string};
  if (payload.code && payload.code !== 200) {
    throw new Error(payload.message || 'OpenList 拒绝执行该操作');
  }
}
