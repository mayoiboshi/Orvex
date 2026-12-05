import type {SearchSourceConfig} from './downloadTypes';
import {
  buildSourceSearchUrl,
  extractFansubAndResolution,
  parseCustomJsonResponse,
  parseHumanSizeToBytes,
  parseRssOrTorznabXml,
  searchAcrossSources,
} from './searchProviders';
import {ensureUniqueSearchSourceIds, parseCustomSourcesJson, validateSearchSource} from './searchSourceStore';

const sampleRss = `<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:nyaa="https://nyaa.si/xmlns/nyaa" xmlns:torznab="http://torznab.com/schemas/2015/feed">
  <channel>
    <item>
      <title><![CDATA[[LoliHouse] Frieren - 01 [WebRip 1080p HEVC-10bit].mkv]]></title>
      <link>https://nyaa.si/view/1001</link>
      <pubDate>Mon, 01 Dec 2026 10:00:00 +0000</pubDate>
      <enclosure url="https://nyaa.si/download/1001.torrent" length="1258291200" type="application/x-bittorrent" />
      <nyaa:seeders>128</nyaa:seeders>
      <nyaa:leechers>14</nyaa:leechers>
      <nyaa:size>1.17 GiB</nyaa:size>
      <nyaa:infoHash>AABBCCDDEEFF00112233445566778899AABBCCDD</nyaa:infoHash>
    </item>
    <item>
      <title>[ANi] Solo Leveling - 02 [1080P]</title>
      <link>magnet:?xt=urn:btih:1111111111111111111111111111111111111111&amp;dn=Solo</link>
      <torznab:attr name="seeders" value="42" />
      <torznab:attr name="size" value="524288000" />
    </item>
  </channel>
</rss>`;

describe('searchProviders & searchSourceStore', () => {
  test('extracts fansub, resolution, and parses RSS/Torznab XML', () => {
    expect(extractFansubAndResolution('[LoliHouse] Frieren - 01 [1080p]')).toEqual({
      fansub: 'LoliHouse',
      resolution: '1080P',
    });
    expect(parseHumanSizeToBytes('1.5 GiB')).toBe(Math.round(1.5 * 1024 ** 3));

    const src: SearchSourceConfig = {
      id: 'nyaa',
      name: 'Nyaa',
      protocol: 'torznab',
      urlTemplate: 'https://nyaa.si/api?q={query}',
      apiKey: 'secret-key',
      enabled: true,
    };
    expect(buildSourceSearchUrl(src, '葬送的芙莉莲')).toContain('apikey=secret-key');

    const items = parseRssOrTorznabXml(sampleRss, src);
    expect(items).toHaveLength(2);
    expect(items[0]).toMatchObject({
      fansub: 'LoliHouse',
      resolution: '1080P',
      downloadKind: 'torrent',
      seeders: 128,
      infoHash: 'aabbccddeeff00112233445566778899aabbccdd',
    });
    expect(items[1]).toMatchObject({
      fansub: 'ANi',
      resolution: '1080P',
      downloadKind: 'magnet',
      seeders: 42,
      sizeBytes: 524288000,
    });
  });

  test('parses custom declarative JSON sources safely and isolates failing sources during concurrent search', async () => {
    const custom: SearchSourceConfig = {
      id: 'custom-api',
      name: 'My API',
      protocol: 'custom-json',
      urlTemplate: 'https://feeds.example.com/search?kw={query}',
      enabled: true,
      jsonConfig: {
        itemsPath: 'data.results',
        titlePath: 'name',
        downloadUrlPath: 'torrentUrl',
        magnetUrlPath: 'magnet',
        sizePath: 'sizeBytes',
        seedersPath: 'seeds',
      },
    };
    const broken: SearchSourceConfig = {
      id: 'broken-rss',
      name: 'Broken Source',
      protocol: 'rss',
      urlTemplate: 'https://broken.example.com/rss?q={query}',
      enabled: true,
    };

    const jsonItems = parseCustomJsonResponse({
      data: {
        results: [
          {
            name: '【字幕组】Test Ep03 [2160p]',
            torrentUrl: 'https://feeds.example.com/t/3.torrent',
            magnet: 'magnet:?xt=urn:btih:2222222222222222222222222222222222222222',
            sizeBytes: 987654321,
            seeds: 88,
          },
        ],
      },
    }, custom);
    expect(jsonItems).toHaveLength(1);
    expect(jsonItems[0]).toMatchObject({
      fansub: '字幕组',
      resolution: '2160P',
      downloadKind: 'magnet',
      seeders: 88,
    });

    const fetchMock = jest.fn(async (url: string) => {
      if (String(url).includes('broken.example.com')) {
        return {ok: false, status: 503, text: async () => ''} as unknown as Response;
      }
      return {
        ok: true,
        status: 200,
        text: async () => JSON.stringify({
          data: {
            results: [{
              name: '[Team] Ep01 [1080p]',
              torrentUrl: 'https://feeds.example.com/1.torrent',
              seeds: 12,
            }],
          },
        }),
      } as unknown as Response;
    });

    const {items, statuses} = await searchAcrossSources('Ep01', [custom, broken], {fetchImpl: fetchMock as typeof fetch});
    expect(items).toHaveLength(1);
    expect(statuses).toEqual([
      {sourceId: 'custom-api', sourceName: 'My API', ok: true, count: 1},
      {sourceId: 'broken-rss', sourceName: 'Broken Source', ok: false, count: 0, error: 'HTTP 503'},
    ]);
  });

  test('validates imported custom JSON sources and rejects unsafe URLs/selectors', () => {
    const jsSchemeUrl = ['javascript', 'alert(1)'].join(':');
    expect(validateSearchSource({
      id: 'bad',
      name: 'Bad',
      protocol: 'rss',
      urlTemplate: jsSchemeUrl,
    })).toBeNull();

    const parsed = parseCustomSourcesJson(JSON.stringify({
      name: 'Custom JSON',
      protocol: 'custom-json',
      urlTemplate: 'https://api.example.com/q?s={query}',
      jsonConfig: {
        itemsPath: 'items',
        titlePath: 'title',
        downloadUrlPath: 'magnet',
      },
    }));
    expect(parsed.ok).toBe(true);
  });

  test('picks Atom enclosure links rather than HTML alternate links, separates HTML login pages from empty feeds, and deduplicates source IDs', async () => {
    const atomSrc: SearchSourceConfig = {
      id: 'atom-src',
      name: 'Atom',
      protocol: 'rss',
      urlTemplate: 'https://atom.example.com/feed?q={query}',
      enabled: true,
    };
    const atomXml = `<?xml version="1.0" encoding="utf-8"?>
      <feed xmlns="http://www.w3.org/2005/Atom">
        <entry>
          <title>[Sub] Show - 05 [1080p]</title>
          <link rel="alternate" type="text/html" href="https://atom.example.com/page/5" />
          <link rel="enclosure" type="application/x-bittorrent" length="104857600" href="https://atom.example.com/5.torrent" />
        </entry>
      </feed>`;
    const parsedItems = parseRssOrTorznabXml(atomXml, atomSrc);
    expect(parsedItems).toHaveLength(1);
    expect(parsedItems[0]).toMatchObject({
      downloadUrl: 'https://atom.example.com/5.torrent',
      downloadKind: 'torrent',
      pageUrl: 'https://atom.example.com/page/5',
      sizeBytes: 104857600,
    });

    const loginSrc: SearchSourceConfig = {
      id: 'login-src',
      name: 'LoginPage',
      protocol: 'rss',
      urlTemplate: 'https://login.example.com/feed?q={query}',
      enabled: true,
    };
    const emptySrc: SearchSourceConfig = {
      id: 'empty-src',
      name: 'EmptyFeed',
      protocol: 'rss',
      urlTemplate: 'https://empty.example.com/feed?q={query}',
      enabled: true,
    };
    const fetchMock = jest.fn(async (url: string) => {
      if (url.includes('login.example.com')) {
        return {ok: true, status: 200, text: async () => '<!DOCTYPE html><html><body>Please login</body></html>'} as unknown as Response;
      }
      return {ok: true, status: 200, text: async () => '<feed xmlns="http://www.w3.org/2005/Atom"></feed>'} as unknown as Response;
    });
    const {statuses} = await searchAcrossSources('Show', [loginSrc, emptySrc], {fetchImpl: fetchMock as typeof fetch});
    expect(statuses[0].ok).toBe(false);
    expect(statuses[1]).toEqual({sourceId: 'empty-src', sourceName: 'EmptyFeed', ok: true, count: 0});

    const unique = ensureUniqueSearchSourceIds(
      [{id: 'mikan', name: 'Dup Mikan', protocol: 'rss', urlTemplate: 'https://dup.example.com?q={query}', enabled: true, apiKey: 'k2'}],
      [{id: 'mikan', name: 'Mikan', protocol: 'rss', urlTemplate: 'https://mikanani.me/RSS/Search?searchstr={query}', enabled: true, apiKey: 'k1'}],
    );
    expect(unique[0].id).not.toBe('mikan');
  });
});
