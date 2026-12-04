import {
  extractFromHtmlMediaPage,
  extractFromOpenListFile,
  runIdempotentExtract,
} from './extractors';
import type {RemoteBackendConfig} from './downloadTypes';

describe('idempotent extractors', () => {
  it('extracts HLS playlist URL and Referer header from HTML media page', async () => {
    const mockFetch = jest.fn(async () => ({
      ok: true,
      status: 200,
      text: async () => `
        <html>
          <head><title>Episode 03 - Bangumi</title></head>
          <body>
            <script>var player = {"url": "https:\\/\\/cdn.example.com\\/hls\\/ep03.m3u8?token=abc"};</script>
          </body>
        </html>
      `,
    })) as unknown as typeof fetch;

    const extracted = await extractFromHtmlMediaPage('https://video.example.com/play/3.html', mockFetch);
    expect(extracted).toEqual({
      kind: 'hls',
      uri: 'https://cdn.example.com/hls/ep03.m3u8?token=abc',
      titleHint: 'Episode 03 - Bangumi.ts',
      headers: {Referer: 'https://video.example.com/play/3.html'},
      extractorHint: {extractorId: 'html-sniffer', pageUrl: 'https://video.example.com/play/3.html'},
    });
  });

  it('extracts direct MP4 URL from HTML video source tag', async () => {
    const mockFetch = jest.fn(async () => ({
      ok: true,
      status: 200,
      text: async () => `
        <html>
          <head><meta property="og:title" content="OP Movie" /></head>
          <body><video><source src="/media/op.mp4?sig=1" type="video/mp4" /></video></body>
        </html>
      `,
    })) as unknown as typeof fetch;

    const extracted = await extractFromHtmlMediaPage('https://video.example.com/watch/op', mockFetch);
    expect(extracted).toEqual({
      kind: 'http',
      uri: 'https://video.example.com/media/op.mp4?sig=1',
      titleHint: 'OP Movie',
      headers: {Referer: 'https://video.example.com/watch/op'},
      extractorHint: {extractorId: 'html-sniffer', pageUrl: 'https://video.example.com/watch/op'},
    });
  });

  it('refreshes OpenList signed direct URL via runIdempotentExtract', async () => {
    const backend: RemoteBackendConfig = {
      id: 'ol-1',
      name: 'My OpenList',
      kind: 'openlist',
      baseUrl: 'https://pan.example.com',
      secret: 'tok-123',
      enabled: true,
    };
    const mockFetch = jest.fn(async () => ({
      ok: true,
      status: 200,
      json: async () => ({
        code: 200,
        message: 'success',
        data: {
          name: 'Frieren - 01.mkv',
          raw_url: 'https://cdn-signed.example.com/dl/frieren01.mkv?exp=999',
          header: {Referer: 'https://pan.example.com/'},
        },
      }),
    })) as unknown as typeof fetch;

    const first = await extractFromOpenListFile(backend, '/Anime/Frieren - 01.mkv', mockFetch);
    expect(first.kind).toBe('http');
    expect(first.uri).toBe('https://cdn-signed.example.com/dl/frieren01.mkv?exp=999');

    const refreshed = await runIdempotentExtract(first.extractorHint, [backend], mockFetch);
    expect(refreshed.uri).toBe('https://cdn-signed.example.com/dl/frieren01.mkv?exp=999');
    expect(refreshed.headers).toEqual({Referer: 'https://pan.example.com/'});
  });

  it('rejects loopback/link-local targets and oversized HTML responses', async () => {
    const mockFetch = jest.fn(async () => ({
      ok: true,
      status: 200,
      headers: {get: () => String(5 * 1024 * 1024)},
      text: async () => '',
    })) as unknown as typeof fetch;

    await expect(extractFromHtmlMediaPage('http://127.0.0.1:8080/play', mockFetch)).rejects.toThrow();
    await expect(extractFromHtmlMediaPage('http://localhost/play', mockFetch)).rejects.toThrow();
    await expect(extractFromHtmlMediaPage('http://169.254.169.254/latest', mockFetch)).rejects.toThrow();
    expect(mockFetch).not.toHaveBeenCalled();

    await expect(extractFromHtmlMediaPage('https://video.example.com/huge', mockFetch)).rejects.toThrow('体积过大');
  });
});
