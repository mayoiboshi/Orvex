import {extractInfoHashFromMagnet, parseManualDownloadInput} from './manualLinkParser';

describe('manualLinkParser', () => {
  test('parses valid hex and base32 magnet links with display name hint', () => {
    const hex = 'magnet:?xt=urn:btih:0123456789ABCDEF0123456789ABCDEF01234567&dn=%E5%90%8D%E4%BE%A6%E6%8E%A2%E6%9F%AF%E5%8D%97+01.mkv';
    expect(extractInfoHashFromMagnet(hex)).toBe('0123456789abcdef0123456789abcdef01234567');
    expect(parseManualDownloadInput(hex)).toEqual({
      ok: true,
      kind: 'magnet',
      uri: hex,
      infoHash: '0123456789abcdef0123456789abcdef01234567',
      titleHint: '名侦探柯南 01.mkv',
    });

    const b32 = 'magnet:?xt=urn:btih:ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
    expect(parseManualDownloadInput(b32)).toMatchObject({
      ok: true,
      kind: 'magnet',
      infoHash: 'abcdefghijklmnopqrstuvwxyz234567',
    });
  });

  test('classifies HTTP torrent vs direct video download links and rejects unsafe schemes', () => {
    expect(parseManualDownloadInput('https://example.com/files/episode01.mkv')).toEqual({
      ok: true,
      kind: 'http',
      uri: 'https://example.com/files/episode01.mkv',
      titleHint: 'episode01.mkv',
    });
    expect(parseManualDownloadInput('https://example.com/123.torrent?token=abc')).toEqual({
      ok: true,
      kind: 'torrent',
      uri: 'https://example.com/123.torrent?token=abc',
      titleHint: '123.torrent',
    });
    expect(parseManualDownloadInput('https://cdn.example.com/hls/master.m3u8?auth=xyz')).toEqual({
      ok: true,
      kind: 'hls',
      uri: 'https://cdn.example.com/hls/master.m3u8?auth=xyz',
      titleHint: 'master.m3u8',
    });
    expect(parseManualDownloadInput('https://anime.example.com/watch/101.html')).toEqual({
      ok: true,
      kind: 'http',
      uri: 'https://anime.example.com/watch/101.html',
      titleHint: '101.html',
      likelyWebPage: true,
    });

    expect(parseManualDownloadInput('')).toMatchObject({ok: false});
    expect(parseManualDownloadInput('magnet:?dn=nohash')).toMatchObject({ok: false});
    const jsSchemeUrl = ['javascript', 'alert(1)'].join(':');
    expect(parseManualDownloadInput(jsSchemeUrl)).toMatchObject({ok: false});
    expect(parseManualDownloadInput('file:///etc/passwd')).toMatchObject({ok: false});
  });
});
