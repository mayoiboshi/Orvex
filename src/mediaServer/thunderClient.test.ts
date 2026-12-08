import {MediaServerApiError} from './embyJellyfinClient';
import {DEFAULT_THUNDER_USER_AGENT} from './thunderAuthBridge';
import {
  normalizeThunderDeviceId,
  parseThunderCredentials,
  serializeThunderCredentials,
  ThunderClient,
} from './thunderClient';

const makeServer = (accessToken?: string) => ({
  id: 'thunder-1',
  kind: 'thunder' as const,
  name: '迅雷云盘',
  baseUrl: 'https://api-pan.xunlei.com',
  rootPath: '/',
  enabled: true,
  accessToken,
});

function jsonResponse(body: unknown, status = 200): Response {
  return {
    ok: status >= 200 && status < 300,
    status,
    text: async () => JSON.stringify(body),
    json: async () => body,
  } as unknown as Response;
}

describe('thunderClient', () => {
  it('parses credentials JSON, normalizes wdi10 device id, and serializes without dropping fields', () => {
    expect(
      normalizeThunderDeviceId('wdi10.0123456789abcdef0123456789abcdef9988'),
    ).toBe('0123456789abcdef0123456789abcdef');
    expect(normalizeThunderDeviceId('plain-dev-id')).toBe('plain-dev-id');

    const serialized = serializeThunderCredentials({
      accessToken: 'acc-1',
      refreshToken: 'ref-1',
      tokenType: 'Bearer',
      captchaToken: 'cap-1',
      deviceId: 'wdi10.0123456789abcdef0123456789abcdef9988',
      clientId: 'Xqp0kJBXWhar3JqH',
      userId: '10086',
      apiBaseUrl: 'https://x-api-pan.xunlei.com',
      extraHeaders: {'x-client-version': '1.0.0'},
      userAgent: DEFAULT_THUNDER_USER_AGENT,
      updatedAtMs: 12345,
    });
    const parsed = parseThunderCredentials(serialized);
    expect(parsed).toMatchObject({
      accessToken: 'acc-1',
      refreshToken: 'ref-1',
      captchaToken: 'cap-1',
      deviceId: 'wdi10.0123456789abcdef0123456789abcdef9988',
      clientId: 'Xqp0kJBXWhar3JqH',
      userId: '10086',
      apiBaseUrl: 'https://x-api-pan.xunlei.com',
      extraHeaders: {'x-client-version': '1.0.0'},
    });
  });

  it('lists folders lazily with pagination, attaches same-dir subtitles, and prefers medias stream URL', async () => {
    const mockFetch = jest.fn(async (input: RequestInfo | URL) => {
      const url = String(input);
      if (url.includes('parent_id=&') && !url.includes('page_token=')) {
        return jsonResponse({
          files: [{id: 'dir-anime', kind: 'drive#folder', name: '新番'}],
        });
      }
      if (url.includes('parent_id=dir-anime') && !url.includes('page_token=')) {
        return jsonResponse({
          files: [
            {
              id: 'vid-1',
              kind: 'drive#file',
              name: 'EVA.mkv',
              size: '2048000',
              modified_time: '2026-01-01T00:00:00Z',
            },
          ],
          next_page_token: 'page-2',
        });
      }
      if (url.includes('parent_id=dir-anime') && url.includes('page_token=page-2')) {
        return jsonResponse({
          files: [
            {id: 'sub-1', kind: 'drive#file', name: 'EVA.ass', size: 1024},
          ],
        });
      }
      if (url.includes('/drive/v1/files/vid-1')) {
        return jsonResponse({
          id: 'vid-1',
          name: 'EVA.mkv',
          size: '2048000',
          web_content_link: 'https://dl.xunlei.com/eva-raw.mkv',
          medias: [
            {is_origin: false, link: {url: 'https://stream.xunlei.com/eva-1080p.mp4'}},
            {is_origin: true, link: {url: 'https://stream.xunlei.com/eva-origin.mkv'}},
          ],
        });
      }
      if (url.includes('/drive/v1/files/sub-1')) {
        return jsonResponse({
          id: 'sub-1',
          name: 'EVA.ass',
          web_content_link: 'https://dl.xunlei.com/eva.ass',
        });
      }
      throw new Error(`Unexpected URL: ${url}`);
    });

    const client = new ThunderClient({fetcher: mockFetch as unknown as typeof fetch});
    const creds = serializeThunderCredentials({
      accessToken: 'acc-live',
      tokenType: 'Bearer',
      captchaToken: 'cap-live',
      deviceId: 'dev-1',
      clientId: 'cli-1',
      userAgent: DEFAULT_THUNDER_USER_AGENT,
    });
    const server = makeServer(creds);

    const entries = await client.listDirectory(server, '/新番');
    expect(entries).toHaveLength(2);
    const video = entries.find(e => e.name === 'EVA.mkv');
    expect(video).toMatchObject({
      id: 'vid-1',
      isVideo: true,
      subtitleEntries: [{name: 'EVA.ass', path: '/新番/EVA.ass', sign: 'sub-1'}],
    });

    const playback = await client.resolvePlayback(server, video!, entries);
    expect(playback.streamUrl).toBe('https://stream.xunlei.com/eva-origin.mkv');
    expect(playback.downloadUrl).toBe('https://dl.xunlei.com/eva-raw.mkv');
    expect(playback.userAgent).toBe(DEFAULT_THUNDER_USER_AGENT);
    expect(playback.subtitles).toEqual([
      {url: 'https://dl.xunlei.com/eva.ass', title: 'EVA.ass', isDefault: true},
    ]);
  });

  it('auto-refreshes expired access token on error_code=16 and persists updated Keychain secret', async () => {
    const persistedSecrets: Array<[string, string]> = [];
    const onCredentialsUpdated = jest.fn();
    let rootAttempt = 0;

    const mockFetch = jest.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = String(input);
      if (url.startsWith('https://xluser-ssl.xunlei.com/v1/auth/token')) {
        return jsonResponse({
          access_token: 'acc-refreshed',
          refresh_token: 'ref-next',
          token_type: 'Bearer',
        });
      }
      if (url.includes('/drive/v1/files')) {
        rootAttempt += 1;
        const authHeader = (init?.headers as Record<string, string>)?.Authorization;
        if (rootAttempt === 1) {
          expect(authHeader).toBe('Bearer acc-stale');
          return jsonResponse({error_code: 16, error: 'token_expired'}, 401);
        }
        expect(authHeader).toBe('Bearer acc-refreshed');
        return jsonResponse({files: []});
      }
      throw new Error(`Unexpected URL: ${url}`);
    });

    const client = new ThunderClient({
      fetcher: mockFetch as unknown as typeof fetch,
      onCredentialsUpdated,
      persistSecret: async (k, v) => {
        persistedSecrets.push([k, v]);
      },
    });
    const staleCreds = serializeThunderCredentials({
      accessToken: 'acc-stale',
      refreshToken: 'ref-1',
      tokenType: 'Bearer',
      clientId: 'cli-1',
      userAgent: DEFAULT_THUNDER_USER_AGENT,
      updatedAtMs: 1000,
    });

    const res = await client.testConnection(makeServer(staleCreds));
    expect(res.serverName).toBe('迅雷云盘');
    expect(persistedSecrets).toHaveLength(1);
    expect(persistedSecrets[0][0]).toBe('mediaServer.token.thunder-1');
    expect(persistedSecrets[0][1]).toContain('acc-refreshed');
    expect(onCredentialsUpdated).toHaveBeenCalledWith('thunder-1', expect.stringContaining('acc-refreshed'));
  });

  it('throws unauthorized MediaServerApiError on captcha expiration (error_code=9) when silentRefresh fails or is unavailable', async () => {
    const mockFetch = jest.fn(async () =>
      jsonResponse({error_code: 9, error: 'captcha_invalid'}, 400),
    );
    const silentRefresh = jest.fn(async () => {
      throw new Error('silent timeout');
    });
    const client = new ThunderClient({
      fetcher: mockFetch as unknown as typeof fetch,
      silentRefresh,
    });
    const server = makeServer(
      serializeThunderCredentials({
        accessToken: 'acc-1',
        tokenType: 'Bearer',
        userAgent: DEFAULT_THUNDER_USER_AGENT,
      }),
    );

    await expect(client.testConnection(server)).rejects.toMatchObject({
      name: 'MediaServerApiError',
      kind: 'unauthorized',
    });
    expect(silentRefresh).toHaveBeenCalledTimes(1);
    await expect(client.testConnection(server)).rejects.toBeInstanceOf(MediaServerApiError);
  });

  it('silently refreshes captcha on error_code=9, forwards extraHeaders & apiBaseUrl, and retries once', async () => {
    const persistedSecrets: Array<[string, string]> = [];
    const onCredentialsUpdated = jest.fn();
    let callCount = 0;

    const mockFetch = jest.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = String(input);
      const headers = init?.headers as Record<string, string>;
      callCount += 1;
      if (callCount === 1) {
        expect(url).toContain('https://api-pan.xunlei.com/drive/v1/files');
        expect(headers['X-Captcha-Token']).toBe('cap-expired');
        return jsonResponse({error_code: 9, error: 'captcha_invalid'}, 400);
      }
      expect(url).toContain('https://x-api-pan.xunlei.com/drive/v1/files');
      expect(headers['X-Captcha-Token']).toBe('cap-fresh');
      expect(headers['X-Device-Id']).toBe('wdi10.raw-device');
      expect(headers['x-client-version']).toBe('web-2.0');
      return jsonResponse({files: []});
    });

    const silentRefresh = jest.fn(async () => ({
      accessToken: 'acc-1',
      tokenType: 'Bearer',
      captchaToken: 'cap-fresh',
      deviceId: 'wdi10.raw-device',
      clientId: 'cli-1',
      apiBaseUrl: 'https://x-api-pan.xunlei.com',
      extraHeaders: {
        'x-captcha-token': 'cap-stale-dup',
        'x-device-id': 'dev-dup',
        'x-client-id': 'cli-dup',
        'x-client-version': 'web-2.0',
      },
      userAgent: DEFAULT_THUNDER_USER_AGENT,
      updatedAtMs: 5000,
    }));

    const client = new ThunderClient({
      fetcher: mockFetch as unknown as typeof fetch,
      silentRefresh,
      onCredentialsUpdated,
      persistSecret: async (k, v) => {
        persistedSecrets.push([k, v]);
      },
    });
    const server = makeServer(
      serializeThunderCredentials({
        accessToken: 'acc-1',
        tokenType: 'Bearer',
        captchaToken: 'cap-expired',
        userAgent: DEFAULT_THUNDER_USER_AGENT,
        updatedAtMs: 1000,
      }),
    );

    const result = await client.testConnection(server);
    expect(result.serverName).toBe('迅雷云盘');
    expect(silentRefresh).toHaveBeenCalledTimes(1);
    expect(persistedSecrets).toHaveLength(1);
    expect(persistedSecrets[0][1]).toContain('cap-fresh');
    expect(onCredentialsUpdated).toHaveBeenCalledWith('thunder-1', expect.stringContaining('cap-fresh'));

    // Ensure zero case-insensitive duplicate HTTP header keys are ever emitted to RN fetch.
    const secondHeaders = mockFetch.mock.calls[1]?.[1]?.headers as Record<string, string>;
    const lowerKeys = Object.keys(secondHeaders).map(k => k.toLowerCase());
    expect(new Set(lowerKeys).size).toBe(lowerKeys.length);
    expect(secondHeaders['x-captcha-token']).toBeUndefined();
    expect(secondHeaders['X-Captcha-Token']).toBe('cap-fresh');
  });

  it('adds, lists, and deletes offline download tasks', async () => {
    const mockFetch = jest.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = String(input);
      if (url.endsWith('/drive/v1/files') && init?.method === 'POST') {
        return jsonResponse({task: {id: 'task-99'}});
      }
      if (url.includes('/drive/v1/tasks?type=offline') && init?.method === 'GET') {
        return jsonResponse({
          tasks: [
            {
              id: 'task-99',
              name: 'AnimePack.mkv',
              file_size: '4096',
              progress: 50,
              phase: 'PHASE_TYPE_RUNNING',
              params: {url: 'magnet:?xt=urn:btih:abc&dn=AnimePack.mkv'},
            },
          ],
        });
      }
      if (url.includes('/drive/v1/tasks?task_ids=task-99') && init?.method === 'DELETE') {
        return jsonResponse({});
      }
      throw new Error(`Unexpected call: ${init?.method} ${url}`);
    });

    const client = new ThunderClient({fetcher: mockFetch as unknown as typeof fetch});
    const server = makeServer(
      serializeThunderCredentials({
        accessToken: 'acc-1',
        tokenType: 'Bearer',
        userAgent: DEFAULT_THUNDER_USER_AGENT,
      }),
    );

    const tid = await client.addOfflineTask(
      server,
      'magnet:?xt=urn:btih:abc&dn=AnimePack.mkv',
    );
    expect(tid).toBe('task-99');

    const tasks = await client.listOfflineTasks(server);
    expect(tasks).toEqual([
      expect.objectContaining({
        taskId: 'remote:thunder-1:thunder:task-99',
        title: 'AnimePack.mkv',
        state: 'downloading',
        progress: 0.5,
        totalBytes: 4096,
      }),
    ]);

    await client.deleteOfflineTask(server, 'task-99', true);
    expect(mockFetch).toHaveBeenCalledWith(
      expect.stringContaining('delete_files=true'),
      expect.objectContaining({method: 'DELETE'}),
    );
  });
});
