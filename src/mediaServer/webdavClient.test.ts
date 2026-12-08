import {WebdavClient, buildWebdavBasicAuthHeader, parseWebdavMultistatusXml} from './webdavClient';
import type {MediaServerConfig} from './mediaServerTypes';

const webdavServer: MediaServerConfig = {
  id: 'wd-1',
  kind: 'webdav',
  name: '极空间 WebDAV',
  baseUrl: 'https://nas.example.com:5006/dav',
  username: 'alex',
  accessToken: 'pass-123',
  rootPath: '/Anime',
  enabled: true,
};

const SAMPLE_XML = `<?xml version="1.0" encoding="utf-8"?>
<D:multistatus xmlns:D="DAV:">
  <D:response>
    <D:href>/dav/Anime/</D:href>
    <D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/Anime/%E8%91%AC%E9%80%81%E7%9A%84%E8%8A%99%E8%8E%89%E8%8E%B2/</D:href>
    <D:propstat><D:prop><D:resourcetype><D:collection/></D:resourcetype></D:prop></D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/Anime/EVA%2001.mkv</D:href>
    <D:propstat>
      <D:prop>
        <D:resourcetype/>
        <D:getcontentlength>943718400</D:getcontentlength>
        <D:getlastmodified>Mon, 01 Dec 2026 10:00:00 GMT</D:getlastmodified>
      </D:prop>
    </D:propstat>
  </D:response>
  <D:response>
    <D:href>/dav/Anime/EVA%2001.sc.ass</D:href>
    <D:propstat><D:prop><D:resourcetype/><D:getcontentlength>42000</D:getcontentlength></D:prop></D:propstat>
  </D:response>
</D:multistatus>`;

describe('WebdavClient', () => {
  it('parses RFC 4918 PROPFIND XML, decodes paths, excludes self dir, and matches same-dir subtitles', () => {
    const entries = parseWebdavMultistatusXml(SAMPLE_XML, webdavServer.baseUrl, '/Anime');
    expect(entries.map(e => ({name: e.name, isDir: e.isDir, path: e.path}))).toEqual([
      {name: '葬送的芙莉莲', isDir: true, path: '/Anime/葬送的芙莉莲'},
      {name: 'EVA 01.mkv', isDir: false, path: '/Anime/EVA 01.mkv'},
    ]);
    const video = entries[1];
    expect(video.isVideo).toBe(true);
    expect(video.size).toBe(943718400);
    expect(video.subtitleEntries).toEqual([
      {
        name: 'EVA 01.sc.ass',
        path: '/Anime/EVA 01.sc.ass',
        url: 'https://nas.example.com:5006/dav/Anime/EVA%2001.sc.ass',
      },
    ]);
  });

  it('builds credential-free file URLs and sends Basic Auth header in PROPFIND', async () => {
    const seenHeaders: Array<Record<string, string>> = [];
    const fetcher = jest.fn(async (_url: string, init?: RequestInit) => {
      seenHeaders.push((init?.headers ?? {}) as Record<string, string>);
      return {
        ok: true,
        status: 207,
        text: async () => SAMPLE_XML,
      } as Response;
    }) as unknown as typeof fetch;

    const client = new WebdavClient({fetcher});
    await client.testConnection(webdavServer);
    const list = await client.listDirectory(webdavServer, '/Anime');
    expect(list).toHaveLength(2);
    expect(seenHeaders[0].Authorization).toBe(buildWebdavBasicAuthHeader('alex', 'pass-123'));

    const fileUrl = client.buildWebdavFileUrl(webdavServer, '/Anime/EVA 01.mkv');
    expect(fileUrl).toBe('https://nas.example.com:5006/dav/Anime/EVA%2001.mkv');
    expect(fileUrl).not.toContain('pass-123');
  });

  it('surfaces unauthorized error on HTTP 401/403', async () => {
    const fetcher = jest.fn(async () => ({
      ok: false,
      status: 401,
      text: async () => '',
    })) as unknown as typeof fetch;

    const client = new WebdavClient({fetcher});
    await expect(client.testConnection(webdavServer)).rejects.toMatchObject({kind: 'unauthorized'});
  });
});
