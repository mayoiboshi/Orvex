import type {RemoteBackendConfig} from './downloadTypes';
import {validateRemoteBackend} from './remoteBackendStore';
import {
  addRemoteBackendTask,
  buildOpenListProxyUrl,
  controlRemoteBackendTask,
  getOpenListFileDirectUrl,
  listOpenListDirectory,
  listOpenListOfflineTools,
  listRemoteBackendTasks,
  testRemoteBackendConnection,
} from './remoteRpcClient';

describe('remoteBackendStore & remoteRpcClient', () => {
  it('validates remote backend URLs and rejects invalid schemes', () => {
    expect(validateRemoteBackend({
      id: 'b1',
      name: 'NAS aria2',
      kind: 'aria2',
      baseUrl: 'http://192.168.1.10:6800/',
    })).toMatchObject({
      id: 'b1',
      baseUrl: 'http://192.168.1.10:6800',
      enabled: true,
    });
    expect(validateRemoteBackend({
      id: 'bad',
      name: 'Bad',
      kind: 'aria2',
      baseUrl: 'ftp://example.com',
    })).toBeNull();
  });

  it('dispatches and lists aria2 JSON-RPC tasks with token secret', async () => {
    const backend: RemoteBackendConfig = {
      id: 'aria2-1',
      name: 'NAS aria2',
      kind: 'aria2',
      baseUrl: 'http://192.168.1.10:6800',
      secret: 'my-secret',
      enabled: true,
    };
    const mockFetch = jest.fn(async (_url: string, init?: RequestInit) => {
      const payload = JSON.parse(String(init?.body ?? '{}'));
      if (payload.method === 'aria2.getVersion') {
        return {ok: true, status: 200, json: async () => ({result: {version: '1.37.0'}})} as Response;
      }
      if (payload.method === 'aria2.addUri') {
        return {ok: true, status: 200, json: async () => ({result: 'gid-001'})} as Response;
      }
      if (payload.method === 'aria2.tellActive') {
        return {
          ok: true,
          status: 200,
          json: async () => ({
            result: [
              {
                gid: 'gid-001',
                status: 'active',
                totalLength: '1000',
                completedLength: '500',
                downloadSpeed: '2048',
                uploadSpeed: '0',
                bittorrent: {info: {name: 'Frieren.mkv'}},
              },
            ],
          }),
        } as Response;
      }
      return {ok: true, status: 200, json: async () => ({result: []})} as Response;
    }) as unknown as typeof fetch;

    expect(await testRemoteBackendConnection(backend, mockFetch)).toBe('aria2 1.37.0');
    await addRemoteBackendTask(backend, 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567', mockFetch);
    const list = await listRemoteBackendTasks(backend, mockFetch);
    expect(list).toHaveLength(1);
    expect(list[0]).toMatchObject({
      taskId: 'remote:aria2-1:aria2:gid-001',
      title: 'Frieren.mkv',
      state: 'downloading',
      progress: 0.5,
      remoteBackendId: 'aria2-1',
    });
    await controlRemoteBackendTask(backend, 'gid-001', 'pause', false, mockFetch);
  });

  it('lists qBittorrent and OpenList directories cleanly', async () => {
    const qbit: RemoteBackendConfig = {
      id: 'qbit-1',
      name: 'Seedbox',
      kind: 'qbittorrent',
      baseUrl: 'https://qbit.example.com',
      username: 'admin',
      secret: 'pass',
      enabled: true,
    };
    const qFetch = jest.fn(async (url: string) => {
      if (url.endsWith('/api/v2/auth/login')) return {ok: true, status: 200, text: async () => 'Ok.'} as Response;
      if (url.includes('/api/v2/torrents/info')) {
        return {
          ok: true,
          status: 200,
          json: async () => [{
            hash: 'abc',
            name: 'Anime.mkv',
            state: 'downloading',
            size: 2000,
            completed: 1000,
            progress: 0.5,
            dlspeed: 4096,
            upspeed: 0,
            num_leechs: 5,
            num_seeds: 2,
          }],
        } as Response;
      }
      return {ok: true, status: 200, text: async () => 'v5.0.0'} as Response;
    }) as unknown as typeof fetch;

    const qList = await listRemoteBackendTasks(qbit, qFetch);
    expect(qList[0]).toMatchObject({taskId: 'remote:qbit-1:qbit:abc', state: 'downloading'});

    const openlist: RemoteBackendConfig = {
      id: 'ol-1',
      name: 'Cloud',
      kind: 'openlist',
      baseUrl: 'https://ol.example.com',
      secret: 'tok',
      enabled: true,
    };
    const olFetch = jest.fn(async () => ({
      ok: true,
      status: 200,
      json: async () => ({
        code: 200,
        data: {content: [{name: '01.mkv', is_dir: false, size: 12345}]},
      }),
    })) as unknown as typeof fetch;
    const entries = await listOpenListDirectory(openlist, '/Anime', olFetch);
    expect(entries).toEqual([{name: '01.mkv', path: '/Anime/01.mkv', isDir: false, size: 12345}]);
  });

  it('rejects OpenList password auth failure without falling back to raw password and lists/controls OpenList tasks', async () => {
    const pwBackend: RemoteBackendConfig = {
      id: 'ol-pw',
      name: 'CloudPW',
      kind: 'openlist',
      baseUrl: 'https://ol.example.com',
      username: 'admin',
      secret: 'raw-password',
      enabled: true,
    };
    const seenAuths: Array<string | undefined> = [];
    const badLoginFetch = jest.fn(async (url: string, init?: RequestInit) => {
      const headers = (init?.headers ?? {}) as Record<string, string>;
      seenAuths.push(headers.Authorization);
      if (url.endsWith('/api/auth/login')) {
        return {ok: true, status: 200, json: async () => ({code: 400, message: 'password wrong'})} as Response;
      }
      return {ok: true, status: 200, json: async () => ({code: 200})} as Response;
    }) as unknown as typeof fetch;

    await expect(testRemoteBackendConnection(pwBackend, badLoginFetch)).rejects.toThrow('password wrong');
    expect(seenAuths).not.toContain('raw-password');

    const tokenBackend: RemoteBackendConfig = {
      id: 'ol-tok',
      name: 'CloudTok',
      kind: 'openlist',
      baseUrl: 'https://ol.example.com',
      secret: 'perm-tok',
      enabled: true,
    };
    const queueFetch = jest.fn(async (url: string) => {
      if (url.includes('/api/admin/task/offline_download/undone')) {
        return {ok: true, status: 200, json: async () => ({code: 200, data: [{tid: 't1', name: 'Ep01.mkv', state: 1, progress: 45}]})} as Response;
      }
      if (url.includes('/api/admin/task/offline_download/done')) {
        return {ok: true, status: 200, json: async () => ({code: 200, data: []})} as Response;
      }
      return {ok: true, status: 200, json: async () => ({code: 200})} as Response;
    }) as unknown as typeof fetch;

    const olTasks = await listRemoteBackendTasks(tokenBackend, queueFetch);
    expect(olTasks).toHaveLength(1);
    expect(olTasks[0]).toMatchObject({taskId: 'remote:ol-tok:openlist:t1', state: 'downloading', progress: 0.45});
    await expect(controlRemoteBackendTask(tokenBackend, 't1', 'remove', true, queueFetch)).rejects.toThrow('OpenList');
  });

  it('rejects aria2 deleteFiles and falls back to removeDownloadResult for stopped records', async () => {
    const aria2: RemoteBackendConfig = {
      id: 'aria2-2',
      name: 'NAS',
      kind: 'aria2',
      baseUrl: 'http://192.168.1.10:6800',
      enabled: true,
    };
    const calls: string[] = [];
    const mockFetch = jest.fn(async (_url: string, init?: RequestInit) => {
      const payload = JSON.parse(String(init?.body ?? '{}'));
      calls.push(payload.method);
      if (payload.method === 'aria2.forceRemove') {
        return {ok: true, status: 200, json: async () => ({error: {message: 'GID#1 is not found'}})} as Response;
      }
      return {ok: true, status: 200, json: async () => ({result: 'OK'})} as Response;
    }) as unknown as typeof fetch;

    await expect(controlRemoteBackendTask(aria2, 'gid-1', 'remove', true, mockFetch)).rejects.toThrow('不支持删除磁盘文件');
    await controlRemoteBackendTask(aria2, 'gid-1', 'remove', false, mockFetch);
    expect(calls).toEqual(['aria2.forceRemove', 'aria2.removeDownloadResult']);
  });

  it('probes OpenList offline tools, avoids hardcoded aria2, and protects against string data.header', async () => {
    const openlist: RemoteBackendConfig = {
      id: 'ol-thunder',
      name: 'OpenList Thunder',
      kind: 'openlist',
      baseUrl: 'https://alist.example.com',
      secret: 'perm-tok',
      downloadDir: '/迅雷云盘/追番',
      transportMode: 'proxy',
      enabled: true,
    };

    let submittedTool: string | undefined;
    const mockFetch = jest.fn(async (url: string, init?: RequestInit) => {
      if (url.includes('/api/public/offline_download_tools')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({code: 200, data: ['aria2', 'Thunder', 'ThunderBrowser']}),
        } as Response;
      }
      if (url.endsWith('/api/fs/add_offline_download')) {
        const body = JSON.parse(String(init?.body ?? '{}'));
        submittedTool = body.tool;
        return {
          ok: true,
          status: 200,
          json: async () => ({code: 200, data: {tasks: [{tid: 'tid-thunder-1'}]}}),
        } as Response;
      }
      if (url.endsWith('/api/fs/get')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({
            code: 200,
            data: {
              name: 'Ep01.mkv',
              size: 1000,
              sign: 'sig-1',
              raw_url: 'https://xunlei.cdn.example.com/ep01.mkv',
              header: '# Folder README Markdown',
            },
          }),
        } as Response;
      }
      return {ok: true, status: 200, json: async () => ({code: 200})} as Response;
    }) as unknown as typeof fetch;

    const tools = await listOpenListOfflineTools(openlist, '/迅雷云盘', mockFetch);
    expect(tools).toEqual(['aria2', 'Thunder', 'ThunderBrowser']);

    const tid = await addRemoteBackendTask(openlist, 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567', mockFetch);
    expect(tid).toBe('tid-thunder-1');
    expect(submittedTool).toBe('Thunder');

    const direct = await getOpenListFileDirectUrl(openlist, '/迅雷云盘/Ep01.mkv', mockFetch);
    expect(direct.rawUrl).toBe(buildOpenListProxyUrl('https://alist.example.com', '/迅雷云盘/Ep01.mkv', 'sig-1'));
    expect(direct.headers).toBeUndefined();
  });
});
