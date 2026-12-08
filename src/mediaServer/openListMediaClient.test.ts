import {OpenListMediaClient} from './openListMediaClient';
import type {MediaServerConfig} from './mediaServerTypes';

const baseServer: MediaServerConfig = {
  id: 'ol-1',
  kind: 'openlist',
  name: '家庭网盘',
  baseUrl: 'https://alist.example.com',
  username: 'orvex',
  accessToken: 'raw-pass',
  authMode: 'password',
  transportMode: 'proxy',
  rootPath: '/迅雷云盘',
  enabled: true,
};

describe('OpenListMediaClient', () => {
  it('tests connection, probes offline tools, and lists directory with matched same-dir subtitles', async () => {
    const fetcher = jest.fn(async (url: string, init?: RequestInit) => {
      if (url.endsWith('/api/auth/login')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({code: 200, data: {token: 'jwt-abc'}}),
        } as Response;
      }
      if (url.endsWith('/api/fs/list')) {
        const body = JSON.parse(String(init?.body ?? '{}'));
        if (body.path === '/迅雷云盘') {
          return {
            ok: true,
            status: 200,
            json: async () => ({
              code: 200,
              data: {
                content: [
                  {name: '2026新番', is_dir: true, size: 0},
                  {name: 'Frieren E01.mkv', is_dir: false, size: 1024, sign: 'sig-vid'},
                  {name: 'Frieren E01.scjp.ass', is_dir: false, size: 200, sign: 'sig-sub'},
                  {name: 'readme.txt', is_dir: false, size: 10},
                ],
              },
            }),
          } as Response;
        }
      }
      if (url.includes('/api/public/offline_download_tools')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({code: 200, data: ['Thunder', 'ThunderBrowser', 'aria2']}),
        } as Response;
      }
      return {ok: false, status: 404, json: async () => ({})} as Response;
    }) as unknown as typeof fetch;

    const client = new OpenListMediaClient({fetcher});
    const testRes = await client.testConnection(baseServer);
    expect(testRes.offlineTools).toEqual(['Thunder', 'ThunderBrowser', 'aria2']);

    const entries = await client.listDirectory(baseServer, '/迅雷云盘');
    expect(entries.map(e => e.name)).toEqual(['2026新番', 'Frieren E01.mkv', 'readme.txt']);
    const video = entries.find(e => e.name === 'Frieren E01.mkv');
    expect(video?.isVideo).toBe(true);
    expect(video?.subtitleEntries).toEqual([
      {
        name: 'Frieren E01.scjp.ass',
        path: '/迅雷云盘/Frieren E01.scjp.ass',
        sign: 'sig-sub',
      },
    ]);
  });

  it('prefers /p proxy URL by default (ignoring string data.header) and merges related subtitles', async () => {
    const fetcher = jest.fn(async (url: string) => {
      if (url.endsWith('/api/auth/login')) {
        return {ok: true, status: 200, json: async () => ({code: 200, data: {token: 'jwt-1'}})} as Response;
      }
      if (url.endsWith('/api/fs/get')) {
        return {
          ok: true,
          status: 200,
          json: async () => ({
            code: 200,
            data: {
              name: 'Frieren E01.mkv',
              size: 123456,
              sign: 'sig-file',
              raw_url: 'https://xunlei-cdn.example.com/dl?uid=1',
              header: '# Directory Markdown Header',
              related: [{name: 'Frieren E01.tc.srt', sign: 'sig-rel'}],
            },
          }),
        } as Response;
      }
      return {ok: true, status: 200, json: async () => ({code: 200})} as Response;
    }) as unknown as typeof fetch;

    const client = new OpenListMediaClient({fetcher});
    const resolved = await client.resolvePlayback(baseServer, '/迅雷云盘/Frieren E01.mkv');
    expect(resolved.isProxy).toBe(true);
    expect(resolved.streamUrl).toBe(
      'https://alist.example.com/p/%E8%BF%85%E9%9B%B7%E4%BA%91%E7%9B%98/Frieren%20E01.mkv?sign=sig-file',
    );
    expect(resolved.subtitles).toEqual([
      {
        url: 'https://alist.example.com/p/%E8%BF%85%E9%9B%B7%E4%BA%91%E7%9B%98/Frieren%20E01.tc.srt?sign=sig-rel',
        title: 'Frieren E01.tc.srt',
        isDefault: true,
      },
    ]);

    const directServer: MediaServerConfig = {...baseServer, transportMode: 'direct'};
    const directRes = await client.resolvePlayback(directServer, '/迅雷云盘/Frieren E01.mkv');
    expect(directRes.isProxy).toBe(false);
    expect(directRes.streamUrl).toBe('https://xunlei-cdn.example.com/dl?uid=1');
  });

  it('surfaces unauthorized error when OpenList rejects credentials', async () => {
    const fetcher = jest.fn(async () => ({
      ok: true,
      status: 200,
      json: async () => ({code: 401, message: 'token expired'}),
    })) as unknown as typeof fetch;

    const client = new OpenListMediaClient({fetcher});
    await expect(
      client.listDirectory({...baseServer, authMode: 'token', accessToken: 'bad-tok'}, '/'),
    ).rejects.toMatchObject({kind: 'unauthorized'});
  });
});
