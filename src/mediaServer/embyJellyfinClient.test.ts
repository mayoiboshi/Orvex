import {
  EmbyJellyfinClient,
  MediaServerApiError,
  embyTicksToMs,
  msToEmbyTicks,
} from './embyJellyfinClient';
import {formatRemoteCompositeId, parseRemoteCompositeId, type MediaServerConfig} from './mediaServerTypes';

function mockResponse(status: number, body: unknown): Response {
  const text = body === null ? '' : JSON.stringify(body);
  return {
    ok: status >= 200 && status < 300,
    status,
    text: async () => text,
  } as unknown as Response;
}

const sampleServer: MediaServerConfig = {
  id: 'jf-1',
  kind: 'jellyfin',
  name: '工作室 Jellyfin',
  baseUrl: 'https://jf.example.com',
  userId: 'user-9',
  username: 'studio',
  enabled: true,
  accessToken: 'tok-abc',
};

describe('EmbyJellyfinClient', () => {
  it('converts milliseconds and Emby/Jellyfin 100ns ticks accurately', () => {
    expect(msToEmbyTicks(1250)).toBe(12_500_000);
    expect(embyTicksToMs(12_500_000)).toBe(1250);
    expect(embyTicksToMs(undefined)).toBe(0);
    expect(formatRemoteCompositeId('emby', 'srv-1', 'item-42')).toBe('emby:srv-1:item-42');
    expect(parseRemoteCompositeId('jellyfin:srv-2:abc:def')).toEqual({
      kind: 'jellyfin',
      serverId: 'srv-2',
      itemId: 'abc:def',
    });
    expect(parseRemoteCompositeId('invalid-id')).toBeNull();
  });

  it('detects public server metadata and exchanges username/password for AccessToken', async () => {
    const fetcher = jest.fn(async (url: RequestInfo | URL) => {
      const u = String(url);
      if (u.endsWith('/System/Info/Public')) {
        return mockResponse(200, {
          ServerName: 'LivingRoom JF',
          Version: '10.9.11',
          ProductName: 'Jellyfin Server',
          Id: 'sys-1',
        });
      }
      if (u.endsWith('/Users/AuthenticateByName')) {
        return mockResponse(200, {
          AccessToken: 'fresh-tok',
          User: {Id: 'uid-7', Name: 'alex'},
        });
      }
      return mockResponse(404, null);
    });

    const client = new EmbyJellyfinClient({fetcher: fetcher as typeof fetch});
    const info = await client.getPublicInfo('https://jf.example.com/');
    expect(info).toEqual({
      serverName: 'LivingRoom JF',
      version: '10.9.11',
      serverId: 'sys-1',
      detectedKind: 'jellyfin',
    });

    const auth = await client.authenticateByName('https://jf.example.com', 'alex', 'pw123');
    expect(auth).toEqual({accessToken: 'fresh-tok', userId: 'uid-7', username: 'alex'});
  });

  it('parses Views, Resume items, Direct Play URLs and external subtitle delivery URLs', async () => {
    const fetcher = jest.fn(async (url: RequestInfo | URL) => {
      const u = String(url);
      if (u.includes('/Users/user-9/Views')) {
        return mockResponse(200, {
          Items: [{Id: 'view-anime', Name: '动画番剧', CollectionType: 'tvshows'}],
        });
      }
      if (u.includes('/Users/user-9/Items/Resume')) {
        return mockResponse(200, {
          Items: [
            {
              Id: 'ep-18',
              Name: '一级魔法使选拔',
              Type: 'Episode',
              SeriesId: 'ser-1',
              SeriesName: '葬送的芙莉莲',
              ParentIndexNumber: 1,
              IndexNumber: 18,
              RunTimeTicks: 14_400_000_000,
              UserData: {PlaybackPositionTicks: 6_000_000_000, Played: false, LastPlayedDate: '2026-12-05T01:00:00Z'},
              ImageTags: {Primary: 'tag-ep'},
              MediaSources: [
                {
                  Id: 'ms-18',
                  MediaStreams: [
                    {Index: 1, Type: 'Audio', Language: 'jpn', DisplayTitle: '日语 FLAC', Codec: 'flac', IsDefault: true},
                    {Index: 2, Type: 'Subtitle', Language: 'chi', DisplayTitle: '简繁特效', Codec: 'ass', IsExternal: true, IsTextSubtitleStream: true, DeliveryUrl: '/Videos/ep-18/ms-18/Subtitles/2/Stream.ass'},
                  ],
                },
              ],
            },
          ],
        });
      }
      return mockResponse(404, null);
    });

    const client = new EmbyJellyfinClient({fetcher: fetcher as typeof fetch});
    const views = await client.getViews(sampleServer);
    expect(views).toEqual([{id: 'view-anime', serverId: 'jf-1', name: '动画番剧', collectionType: 'tvshows'}]);

    const resume = await client.getResumeItems(sampleServer);
    expect(resume).toHaveLength(1);
    expect(resume[0]).toMatchObject({
      compositeId: 'jellyfin:jf-1:ep-18',
      durationMs: 1_440_000,
      positionMs: 600_000,
      seriesName: '葬送的芙莉莲',
      episodeNumber: 18,
      directStreamUrl: 'https://jf.example.com/Videos/ep-18/stream?Static=true&api_key=tok-abc&MediaSourceId=ms-18',
    });
    expect(resume[0].subtitleStreams[0].deliveryUrl).toBe(
      'https://jf.example.com/Videos/ep-18/ms-18/Subtitles/2/Stream.ass?api_key=tok-abc',
    );
  });

  it('classifies 401/403 as unauthorized and posts Sessions progress ticks', async () => {
    const fetcher = jest.fn(async (url: RequestInfo | URL, init?: RequestInit) => {
      const u = String(url);
      if (u.endsWith('/Sessions/Playing/Progress')) {
        const body = JSON.parse(String(init?.body ?? '{}'));
        expect(body).toMatchObject({
          ItemId: 'ep-18',
          MediaSourceId: 'ms-18',
          PlaySessionId: 'ps-1',
          PositionTicks: 9_000_000_000,
          IsPaused: true,
          PlayMethod: 'DirectPlay',
        });
        return mockResponse(204, null);
      }
      return mockResponse(401, null);
    });

    const client = new EmbyJellyfinClient({fetcher: fetcher as typeof fetch});
    await client.reportPlaybackProgress(sampleServer, {
      itemId: 'ep-18',
      mediaSourceId: 'ms-18',
      playSessionId: 'ps-1',
      positionMs: 900_000,
      isPaused: true,
    });

    await expect(client.getViews(sampleServer)).rejects.toMatchObject({
      name: 'MediaServerApiError',
      kind: 'unauthorized',
      statusCode: 401,
    } satisfies Partial<MediaServerApiError>);
  });
});
