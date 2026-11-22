import {
  emptyAnimeMetadataState,
  parseAnimeEpisode,
  parseAnimeMetadataState,
  parseAnimeSubject,
} from './animeModels';

const subject = (id: number, extra: Record<string, unknown> = {}) => ({
  id, type: 2, name: `Subject ${id}`, name_cn: '测试作品', eps: 12,
  rating: {score: 8.2, rank: 15}, images: {common: 'https://lain.bgm.tv/pic/cover/l/1.jpg'},
  infobox: [{key: '别名', value: [{v: 'Alias'}]}], ...extra,
});

describe('anime metadata models', () => {
  it('parses optional Bangumi fields without inventing missing values', () => {
    expect(parseAnimeSubject(subject(42))).toMatchObject({
      id: 42, type: 2, totalEpisodes: 12, score: 8.2,
      aliases: ['Alias'], posterUrl: 'https://lain.bgm.tv/pic/cover/l/1.jpg',
    });
    expect(parseAnimeSubject({id: 2, name: 'Title'})).toMatchObject({
      id: 2, type: 0, totalEpisodes: null, score: null, posterUrl: null,
    });
    expect(parseAnimeSubject({id: 0, name: 'Invalid'})).toBeNull();
    expect(parseAnimeSubject({id: 3, name: 'No title'})).not.toBeNull();
    expect(parseAnimeSubject(subject(4, {images: {common: 'http://invalid.test/a'}}))?.posterUrl).toBeNull();
    expect(parseAnimeSubject(subject(5, {summary: 'x'.repeat(2500)}))?.summary).toHaveLength(2000);
  });

  it('parses episode identity and keeps unavailable details empty', () => {
    expect(parseAnimeEpisode({id: 9, subject_id: 42, type: 0, sort: 3, ep: 3, duration_seconds: 1440})).toEqual({
      id: 9, subjectId: 42, type: 0, sort: 3, ep: 3, name: '', nameCn: '',
      summary: '', airdate: '', duration: '1440',
    });
    expect(parseAnimeEpisode({id: 0, subject_id: 42})).toBeNull();
  });

  it('isolates invalid metadata rows, enforces animation subjects and round trips valid v1', () => {
    const mediaId = '8fa2e557-9ff1-44c3-8c51-520f99ccfa3d';
    const value = {
      ...emptyAnimeMetadataState(),
      records: {
        [mediaId]: {
          mediaId, query: ' title ', status: 'matched', updatedAtMs: 50,
          matcherVersion: 2, subject: subject(42), candidates: [subject(43)], manual: true,
        },
        'bad-row': {mediaId: 'bad-row'},
        'wrong-type': {
          mediaId: '5268b1a8-7c2b-4052-a7a5-3c5ef806cc64', query: 'x',
          status: 'matched', updatedAtMs: 51, subject: subject(44, {type: 1}),
        },
      },
      queryCache: {
        title: {query: 'title', subjects: [subject(45), {name: 'bad'}], fetchedAtMs: 1, expiresAtMs: 2},
      },
    };
    const parsed = parseAnimeMetadataState(value);
    expect(parsed.records).toHaveProperty(mediaId);
    expect(Object.keys(parsed.records)).toHaveLength(1);
    expect(parsed.records[mediaId].matcherVersion).toBe(2);
    expect(parsed.queryCache.title.subjects).toHaveLength(1);
    expect(parsed.queryCache.title.total).toBeNull();
    expect(parseAnimeMetadataState({...value, schemaVersion: 9})).toEqual(emptyAnimeMetadataState());
    expect(parseAnimeMetadataState(JSON.parse(JSON.stringify(parsed)))).toEqual(parsed);
  });
});
