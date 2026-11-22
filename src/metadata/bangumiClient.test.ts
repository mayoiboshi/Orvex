import {BangumiApiError, BangumiClient} from './bangumiClient';

function jsonResponse(status: number, body: unknown, headers: Record<string, string> = {}): Response {
  return {
    ok: status >= 200 && status < 300,
    status,
    headers: {get: (name: string) => headers[name] ?? headers[name.toLowerCase()] ?? null} as Headers,
    json: async () => body,
  } as Response;
}

const subject = (id: number, type = 2) => ({id, type, name: `Subject ${id}`});

describe('BangumiClient', () => {
  it('validates and filters paginated response rows, and requests only animation subjects', async () => {
    const fetcher = jest.fn(async (_url: RequestInfo, _init?: RequestInit) => jsonResponse(200, {
      total: 3, limit: 10, offset: 0,
      data: [subject(1), subject(2, 1), {id: -1, name: 'bad'}],
    }));
    const client = new BangumiClient({userAgent: 'OrvexRN/test', fetcher, minimumRequestIntervalMs: 0});
    const page = await client.searchSubjects(' anime ', {limit: 10});
    expect(page).toMatchObject({total: 3, limit: 10, offset: 0, data: [{id: 1, type: 2}]});
    expect(fetcher).toHaveBeenCalledWith(
      'https://api.bgm.tv/v0/search/subjects?limit=10&offset=0',
      expect.objectContaining({method: 'POST', headers: expect.objectContaining({'User-Agent': 'OrvexRN/test'})}),
    );
    expect(JSON.parse(fetcher.mock.calls[0]?.[1]?.body as string)).toEqual({
      keyword: 'anime', sort: 'match', filter: {type: [2]},
    });
  });

  it('rejects a requested subject if response type/id differs', async () => {
    const client = new BangumiClient({
      userAgent: 'OrvexRN/test', minimumRequestIntervalMs: 0,
      fetcher: jest.fn(async () => jsonResponse(200, subject(22, 1))),
    });
    await expect(client.getSubject(22)).rejects.toMatchObject({kind: 'invalidResponse'});
  });

  it('requests a bounded episode page for one subject and drops unrelated episode rows', async () => {
    const fetcher = jest.fn(async (_url: RequestInfo, _init?: RequestInit) => jsonResponse(200, {
      total: 2, limit: 1, offset: 1,
      data: [
        {id: 8, subject_id: 22, type: 0, sort: 2, name: 'Episode'},
        {id: 9, subject_id: 23, type: 0, sort: 2, name: 'Wrong subject'},
      ],
    }));
    const client = new BangumiClient({userAgent: 'OrvexRN/test', fetcher, minimumRequestIntervalMs: 0});
    const page = await client.getEpisodes(22, {limit: 1, offset: 1});
    expect(page.data.map(item => item.id)).toEqual([8]);
    expect(fetcher.mock.calls[0]?.[0]).toBe('https://api.bgm.tv/v0/episodes?subject_id=22&type=0&limit=1&offset=1');
  });

  it('spaces consecutive requests by the configured minimum interval', async () => {
    const startedAt: number[] = [];
    const fetcher = jest.fn(async () => {
      startedAt.push(Date.now());
      return jsonResponse(200, subject(startedAt.length));
    });
    const client = new BangumiClient({userAgent: 'OrvexRN/test', fetcher, minimumRequestIntervalMs: 40});
    await client.getSubject(1);
    await client.getSubject(2);
    expect(startedAt).toHaveLength(2);
    expect(startedAt[1] - startedAt[0]).toBeGreaterThanOrEqual(35);
  });

  it('honors Retry-After before allowing another HTTP request', async () => {
    const fetcher = jest.fn()
      .mockResolvedValueOnce(jsonResponse(429, {}, {'Retry-After': '30'}))
      .mockResolvedValueOnce(jsonResponse(200, subject(22)));
    const client = new BangumiClient({userAgent: 'OrvexRN/test', fetcher, minimumRequestIntervalMs: 0});
    await expect(client.getSubject(22)).rejects.toMatchObject({kind: 'rateLimited', retryAfterMs: 30_000});
    await expect(client.getSubject(22)).rejects.toMatchObject({kind: 'rateLimited'});
    expect(fetcher).toHaveBeenCalledTimes(1);
  });

  it('distinguishes caller cancellation and timeout', async () => {
    const cancelledController = new AbortController();
    const waitingFetcher = jest.fn((_url: string, init: RequestInit) => new Promise<Response>((_resolve, reject) => {
      init.signal?.addEventListener('abort', () => reject(new Error('aborted')), {once: true});
    }));
    const client = new BangumiClient({userAgent: 'OrvexRN/test', fetcher: waitingFetcher as typeof fetch, minimumRequestIntervalMs: 0, timeoutMs: 200});
    const cancelled = client.getSubject(9, {signal: cancelledController.signal});
    cancelledController.abort();
    await expect(cancelled).rejects.toMatchObject({kind: 'cancelled'});

    const timeoutClient = new BangumiClient({
      userAgent: 'OrvexRN/test', minimumRequestIntervalMs: 0, timeoutMs: 1,
      fetcher: waitingFetcher as typeof fetch,
    });
    await expect(timeoutClient.getSubject(9)).rejects.toMatchObject({kind: 'timeout'});
  });

  it('rejects malformed page envelopes with a typed error', async () => {
    const client = new BangumiClient({
      userAgent: 'OrvexRN/test', minimumRequestIntervalMs: 0,
      fetcher: jest.fn(async () => jsonResponse(200, {total: 0, data: null})),
    });
    try {
      await client.searchSubjects('valid');
      throw new Error('expected validation error');
    } catch (error) {
      expect(error).toBeInstanceOf(BangumiApiError);
      expect(error).toMatchObject({kind: 'invalidResponse'});
    }
  });

  it('preserves unknown result totals so the controller can require review', async () => {
    const client = new BangumiClient({
      userAgent: 'OrvexRN/test', minimumRequestIntervalMs: 0,
      fetcher: jest.fn(async () => jsonResponse(200, {data: [subject(3)]})),
    });
    const page = await client.searchSubjects('title');
    expect(page.total).toBeNull();
    expect(page.data).toHaveLength(1);
  });
});
