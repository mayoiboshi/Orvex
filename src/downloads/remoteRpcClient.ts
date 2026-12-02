import type {
  DownloadState,
  DownloadTaskSnapshot,
  OpenListEntry,
  RemoteBackendConfig,
} from './downloadTypes';

const RPC_TIMEOUT_MS = 9000;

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
  if (backend.secret && !backend.username) return backend.secret;
  if (backend.username && backend.secret) {
    const res = await fetchWithTimeout(
      `${backend.baseUrl.replace(/\/+$/, '')}/api/auth/login`,
      {
        method: 'POST',
        headers: {'Content-Type': 'application/json'},
        body: JSON.stringify({username: backend.username, password: backend.secret}),
      },
      fetchImpl,
    );
    if (res.ok) {
      const payload = (await res.json()) as {code?: number; data?: {token?: string}};
      if (payload.code === 200 && payload.data?.token) return payload.data.token;
    }
  }
  return backend.secret;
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
): Promise<{name: string; size: number; rawUrl: string; headers?: Record<string, string>}> {
  const token = await resolveOpenListToken(backend, fetchImpl);
  const normalized = path.startsWith('/') ? path : `/${path}`;
  const res = await fetchWithTimeout(
    `${backend.baseUrl.replace(/\/+$/, '')}/api/fs/get`,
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
    data?: {name?: string; size?: number; raw_url?: string; header?: Record<string, string>};
  };
  if (payload.code && payload.code !== 200) {
    throw new Error(payload.message || 'OpenList 拒绝返回直链');
  }
  const rawUrl = payload.data?.raw_url?.trim() ?? '';
  if (!rawUrl) throw new Error('OpenList 未返回有效 raw_url');
  return {
    name: payload.data?.name || normalized.split('/').pop() || 'video.mp4',
    size: payload.data?.size ?? 0,
    rawUrl,
    ...(payload.data?.header ? {headers: payload.data.header} : {}),
  };
}

export async function addRemoteBackendTask(
  backend: RemoteBackendConfig,
  uri: string,
  fetchImpl: typeof fetch = fetch,
): Promise<void> {
  if (backend.kind === 'aria2') {
    const opts = backend.downloadDir ? [{dir: backend.downloadDir}] : [];
    await callAria2Rpc(backend, 'aria2.addUri', [[uri], ...opts], fetchImpl);
    return;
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
    return;
  }

  const token = await resolveOpenListToken(backend, fetchImpl);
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
        path: backend.downloadDir || '/',
        tool: 'aria2',
      }),
    },
    fetchImpl,
  );
  if (!res.ok) throw new Error(`OpenList 推送离线失败（HTTP ${res.status}）`);
  const payload = (await res.json()) as {code?: number; message?: string};
  if (payload.code && payload.code !== 200) {
    throw new Error(payload.message || 'OpenList 离线任务创建失败');
  }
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
  return [];
}

export async function controlRemoteBackendTask(
  backend: RemoteBackendConfig,
  rawId: string,
  action: 'pause' | 'resume' | 'remove',
  deleteFiles = false,
  fetchImpl: typeof fetch = fetch,
): Promise<void> {
  if (backend.kind === 'aria2') {
    const method =
      action === 'pause'
        ? 'aria2.pause'
        : action === 'resume'
          ? 'aria2.unpause'
          : 'aria2.remove';
    await callAria2Rpc(backend, method, [rawId], fetchImpl);
    return;
  }
  if (backend.kind === 'qbittorrent') {
    await ensureQbitSession(backend, fetchImpl);
    const base = backend.baseUrl.replace(/\/+$/, '');
    if (action === 'remove') {
      await fetchWithTimeout(
        `${base}/api/v2/torrents/delete`,
        {
          method: 'POST',
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: `hashes=${encodeURIComponent(rawId)}&deleteFiles=${deleteFiles ? 'true' : 'false'}`,
          credentials: 'include',
        },
        fetchImpl,
      );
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
      await fetchWithTimeout(
        `${base}/api/v2/torrents/${fallback}`,
        {
          method: 'POST',
          headers: {'Content-Type': 'application/x-www-form-urlencoded'},
          body: `hashes=${encodeURIComponent(rawId)}`,
          credentials: 'include',
        },
        fetchImpl,
      );
    }
  }
}
