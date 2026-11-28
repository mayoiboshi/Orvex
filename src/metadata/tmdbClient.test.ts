import {pickBestTvMatch, TmdbApiError, TmdbClient} from './tmdbClient';
import type {TmdbSearchResult} from './tmdbModels';

function jsonResponse(body: unknown, status = 200) {
  return {
    ok: status >= 200 && status < 300,
    status,
    json: async () => body,
  } as unknown as Response;
}

describe('TmdbClient', () => {
  it('fails fast with missingCredentials when API key is empty', async () => {
    const fetcher = jest.fn();
    const client = new TmdbClient({apiKey: '  ', fetcher: fetcher as unknown as typeof fetch});
    await expect(client.searchTv('葬送的芙莉莲')).rejects.toMatchObject({
      name: 'TmdbApiError',
      kind: 'missingCredentials',
    });
    expect(fetcher).not.toHaveBeenCalled();
  });

  it('uses api_key query param for v3 keys and Bearer header for JWT tokens', async () => {
    const fetcher = jest.fn(async (_url: string, _init?: RequestInit) =>
      jsonResponse({images: {base_url: 'https://image.tmdb.org/t/p/'}}),
    );
    const v3 = new TmdbClient({apiKey: 'v3_short_key', fetcher: fetcher as unknown as typeof fetch});
    await v3.verifyCredentials();
    expect(fetcher.mock.calls[0][0]).toContain('api_key=v3_short_key');

    const token = 'eyJhbGciOiJIUzI1NiJ9.eyJhdWQiOiIxMjMifQ.signaturevalue';
    const v4 = new TmdbClient({
      apiKey: token,
      baseUrl: 'https://proxy.example.com',
      fetcher: fetcher as unknown as typeof fetch,
    });
    await v4.verifyCredentials();
    const [url, init] = fetcher.mock.calls[1] as [string, RequestInit];
    expect(url).toBe('https://proxy.example.com/3/configuration');
    expect((init.headers as Record<string, string>).Authorization).toBe(`Bearer ${token}`);
  });

  it('picks best TV match by exact title, year, and JP origin', () => {
    const candidates: TmdbSearchResult[] = [
      {
        id: 1,
        mediaType: 'tv',
        name: 'Frieren Documentary',
        originalName: 'Frieren Documentary',
        firstAirDate: '2020-01-01',
        overview: '',
        posterUrl: null,
        backdropUrl: null,
        voteAverage: 6.5,
        originCountries: ['US'],
      },
      {
        id: 209867,
        mediaType: 'tv',
        name: '葬送的芙莉莲',
        originalName: '葬送のフリーレン',
        firstAirDate: '2023-09-29',
        overview: '',
        posterUrl: 'https://image.tmdb.org/t/p/w500/poster.jpg',
        backdropUrl: 'https://image.tmdb.org/t/p/w780/backdrop.jpg',
        voteAverage: 8.8,
        originCountries: ['JP'],
      },
    ];
    expect(pickBestTvMatch('葬送的芙莉莲', candidates, 2023)?.id).toBe(209867);
  });

  it('parses zh-CN TV detail, PNG clearlogo priority, US content rating, aggregate credits, and season episodes', async () => {
    const fetcher = jest.fn(async (url: string) => {
      if (url.includes('/3/tv/209867/season/1')) {
        return jsonResponse({
          episodes: [
            {
              season_number: 1,
              episode_number: 1,
              name: '冒险的结束',
              overview: '英雄辛美尔一行人击败了魔王，凯旋王都。',
              air_date: '2023-09-29',
              runtime: 25,
              still_path: '/ep1.jpg',
              vote_average: 8.4,
            },
            {
              season_number: 1,
              episode_number: 2,
              name: '也不一定要是魔法…',
              overview: '芙莉莲前往拜访海塔。',
              air_date: '2023-09-29',
              runtime: 24,
              still_path: '/ep2.jpg',
              vote_average: 8.1,
            },
          ],
        });
      }
      return jsonResponse({
        id: 209867,
        name: '葬送的芙莉莲',
        original_name: '葬送のフリーレン',
        overview: '打倒魔王之后的故事。',
        first_air_date: '2023-09-29',
        origin_country: ['JP'],
        genres: [{id: 16, name: '动画'}, {id: 10759, name: '动作冒险'}],
        number_of_episodes: 28,
        episode_run_time: [25],
        poster_path: '/poster.jpg',
        backdrop_path: '/backdrop.jpg',
        vote_average: 8.54,
        vote_count: 1400,
        images: {
          logos: [
            {iso_639_1: 'zh', file_path: '/bad.svg', vote_average: 9.0, vote_count: 100},
            {iso_639_1: 'en', file_path: '/en_logo.png', vote_average: 8.0, vote_count: 50},
            {iso_639_1: 'zh', file_path: '/zh_logo.png', vote_average: 7.0, vote_count: 20},
          ],
        },
        content_ratings: {
          results: [
            {iso_3166_1: 'JP', rating: 'G'},
            {iso_3166_1: 'US', rating: 'TV-14'},
          ],
        },
        aggregate_credits: {
          cast: [
            {id: 101, name: '种崎敦美', roles: [{character: '芙莉莲'}], profile_path: '/tanezaki.jpg'},
          ],
        },
        external_ids: {imdb_id: 'tt22248376'},
        seasons: [{season_number: 1, name: '第 1 季', episode_count: 28, air_date: '2023-09-29', poster_path: '/s1.jpg'}],
      });
    });

    const client = new TmdbClient({
      apiKey: 'demo_key',
      imageBaseUrl: 'https://img.example.com',
      fetcher: fetcher as unknown as typeof fetch,
    });
    const detail = await client.getTvDetail(209867);
    expect(detail.title).toBe('葬送的芙莉莲');
    expect(detail.clearlogoUrl).toBe('https://img.example.com/t/p/w500/zh_logo.png');
    expect(detail.backdropUrl).toBe('https://img.example.com/t/p/w1280/backdrop.jpg');
    expect(detail.contentRating).toBe('TV-14');
    expect(detail.imdbId).toBe('tt22248376');
    expect(detail.ratings.tmdb).toEqual({score: 8.5, voteCount: 1400});
    expect(detail.cast[0]).toEqual({
      id: 101,
      name: '种崎敦美',
      character: '芙莉莲',
      profileUrl: 'https://img.example.com/t/p/w300/tanezaki.jpg',
    });

    const episodes = await client.getTvSeason(209867, 1);
    expect(episodes).toHaveLength(2);
    expect(episodes[0]).toMatchObject({
      seasonNumber: 1,
      episodeNumber: 1,
      name: '冒险的结束',
      stillUrl: 'https://img.example.com/t/p/w500/ep1.jpg',
      runtimeMinutes: 25,
    });
  });

  it('maps 401 and 429 errors cleanly', async () => {
    const authClient = new TmdbClient({
      apiKey: 'bad',
      fetcher: jest.fn(async () => jsonResponse({}, 401)) as unknown as typeof fetch,
    });
    await expect(authClient.verifyCredentials()).rejects.toBeInstanceOf(TmdbApiError);
    await expect(authClient.verifyCredentials()).rejects.toMatchObject({kind: 'authorization'});

    const rateClient = new TmdbClient({
      apiKey: 'ok',
      fetcher: jest.fn(async () => jsonResponse({}, 429)) as unknown as typeof fetch,
    });
    await expect(rateClient.verifyCredentials()).rejects.toMatchObject({kind: 'rateLimited'});
  });
});
