import type {ImportedMedia} from '../media/libraryState';
import type {AnimeSubject} from './animeModels';
import {parseAnimeMetadataRecord} from './animeModels';
import {animeMediaFingerprint, exactAnimeMatches} from './metadataMatcher';

const video: ImportedMedia = {
  id: '8fa2e557-9ff1-44c3-8c51-520f99ccfa3d',
  relativePath: 'Imports/8fa2e557-9ff1-44c3-8c51-520f99ccfa3d/Show (2024) - 03.mkv',
  name: 'Show (2024) - 03.mkv',
  importedAtMs: 100,
};

function subject(overrides: Partial<AnimeSubject> = {}): AnimeSubject {
  return {
    id: 42, type: 2, name: 'Show', nameCn: '作品', summary: '', date: '2024-01-01',
    platform: 'TV', totalEpisodes: 12, score: null, rank: null, aliases: [], posterUrl: null,
    ...overrides,
  };
}

describe('conservative Bangumi metadata matching', () => {
  it('accepts exact normalized title only with compatible date and known episode bound', () => {
    const result = exactAnimeMatches(video, [subject()]);
    expect(result.query).toBe('Show');
    expect(result.subjects.map(item => item.id)).toEqual([42]);
    expect(result.eligibleSubjects.map(item => item.id)).toEqual([42]);
  });

  it('keeps unbounded/over-bound episodes and year conflicts out of automatic matches', () => {
    expect(exactAnimeMatches(video, [subject({totalEpisodes: null})]).eligibleSubjects).toEqual([]);
    expect(exactAnimeMatches(video, [subject({totalEpisodes: 2})]).eligibleSubjects).toEqual([]);
    expect(exactAnimeMatches(video, [subject({date: '2020-01-01'})]).eligibleSubjects).toEqual([]);
    expect(exactAnimeMatches(video, [subject({date: ''})]).eligibleSubjects).toEqual([]);
  });

  it('requires explicit matching season evidence for later seasons', () => {
    const secondSeason: ImportedMedia = {...video, name: 'Show S02E03.mkv'};
    expect(exactAnimeMatches(secondSeason, [subject({aliases: ['Show']})]).eligibleSubjects).toEqual([]);
    expect(exactAnimeMatches(secondSeason, [subject({name: 'Show 第二季', aliases: ['Show']})]).eligibleSubjects).toHaveLength(1);
  });

  it('keeps ordinary trailing numbers in the title instead of treating them as episode numbers', () => {
    const ordinaryTitle: ImportedMedia = {...video, name: 'The 100.mkv'};
    const result = exactAnimeMatches(ordinaryTitle, [subject({name: 'The'})]);
    expect(result.query).toBe('The 100');
    expect(result.eligibleSubjects).toEqual([]);
  });

  it('matches exact aliases and rejects non-animation subjects', () => {
    const candidates = [
      subject({id: 11, name: 'Other', aliases: ['Show']}),
      subject({id: 12, name: 'Show', type: 1}),
    ];
    const result = exactAnimeMatches(video, candidates);
    expect(result.subjects.map(item => item.id)).toEqual([11]);
  });

  it('keeps animeMediaFingerprint bounded for very long filenames while distinguishing episodes', () => {
    const longTitle = 'UltraLongAnimeTitleWithoutSpacesOrBreaks'.repeat(10);
    const ep1: ImportedMedia = {...video, name: `[Group] ${longTitle} - 01.mkv`};
    const ep2: ImportedMedia = {...video, name: `[Group] ${longTitle} - 02.mkv`};
    const fp1 = animeMediaFingerprint(ep1);
    const fp2 = animeMediaFingerprint(ep2);
    expect(fp1.length).toBeLessThanOrEqual(200);
    expect(fp2.length).toBeLessThanOrEqual(200);
    expect(fp1).not.toBe(fp2);
    const parsed = parseAnimeMetadataRecord({
      mediaId: video.id,
      query: longTitle,
      status: 'matched',
      updatedAtMs: 1000,
      matcherVersion: 2,
      mediaFingerprint: fp1,
      subject: subject(),
      candidates: [],
      manual: false,
    });
    expect(parsed?.mediaFingerprint).toBe(fp1);
  });
});
