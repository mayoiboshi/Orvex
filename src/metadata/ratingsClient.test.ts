import {fetchExternalRatings} from './ratingsClient';

function jsonResponse(body: unknown, status = 200) {
  return {
    ok: status >= 200 && status < 300,
    status,
    json: async () => body,
  } as unknown as Response;
}

describe('fetchExternalRatings', () => {
  it('combines TMDB, Bangumi, MDBList (IMDb/Trakt/RT/Metacritic), and OMDb gaps', async () => {
    const fetcher = jest.fn(async (url: string) => {
      if (url.startsWith('https://api.mdblist.com/')) {
        return jsonResponse({
          ratings: [
            {source: 'imdb', value: 8.4, votes: 95000},
            {source: 'trakt', value: 82, votes: 4200},
            {source: 'tomatoes', value: 100},
            {source: 'popcorn', value: 92},
          ],
        });
      }
      if (url.startsWith('https://www.omdbapi.com/')) {
        return jsonResponse({
          Response: 'True',
          imdbRating: '8.4',
          Ratings: [
            {Source: 'Rotten Tomatoes', Value: '100%'},
            {Source: 'Metacritic', Value: '88/100'},
          ],
        });
      }
      return jsonResponse({}, 404);
    });

    const ratings = await fetchExternalRatings({
      tmdbId: 209867,
      imdbId: 'tt22248376',
      mediaType: 'tv',
      tmdbScore: 8.5,
      tmdbVoteCount: 1400,
      bangumiScore: 8.6,
      bangumiRank: 12,
      mdblistApiKey: 'mdb_key',
      omdbApiKey: 'omdb_key',
      fetcher: fetcher as unknown as typeof fetch,
    });

    expect(ratings.tmdb).toEqual({score: 8.5, voteCount: 1400});
    expect(ratings.bangumi).toEqual({score: 8.6, rank: 12});
    expect(ratings.imdb).toEqual({score: 8.4, votes: 95000, id: 'tt22248376'});
    expect(ratings.trakt).toEqual({score: 8.2, votes: 4200});
    expect(ratings.rottenTomatoes).toEqual({criticsScore: 100, audienceScore: 92});
    expect(ratings.metacritic).toEqual({score: 88});
  });

  it('degrades gracefully when MDBList or OMDb fails or times out', async () => {
    const fetcher = jest.fn(async () => {
      throw new Error('network error');
    });

    const ratings = await fetchExternalRatings({
      tmdbId: 209867,
      imdbId: 'tt22248376',
      tmdbScore: 8.5,
      bangumiScore: 8.6,
      mdblistApiKey: 'mdb_key',
      omdbApiKey: 'omdb_key',
      fetcher: fetcher as unknown as typeof fetch,
    });

    expect(ratings.tmdb).toEqual({score: 8.5});
    expect(ratings.bangumi).toEqual({score: 8.6});
    expect(ratings.imdb).toBeUndefined();
    expect(ratings.rottenTomatoes).toBeUndefined();
  });
});
