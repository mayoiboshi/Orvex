import {buildHomeViewModel, homeReplacesMiniPlayer} from './homeViewModel';
import type {ImportedMedia, PlaybackRecord} from '../media/libraryState';
import type {AnimeMetadataRecord, AnimeSubject} from '../metadata/animeModels';
import {ANIME_MATCHER_VERSION, animeMediaFingerprint} from '../metadata/metadataMatcher';

const media = (id: string, importedAtMs = 1): ImportedMedia => ({id, name: `Show S01E${id.padStart(2, '0')}.mkv`, relativePath: '', importedAtMs});
const history = (id: string, updatedAtMs = 1, positionMs = 50): PlaybackRecord => ({mediaId: id, updatedAtMs, positionMs, durationMs: 100});

test('filters absent media before picking hero, deduplicates by latest history and orders recent watches', () => {
  const model = buildHomeViewModel([media('1'), media('2'), media('1')], [history('missing', 99), history('1', 3), history('2', 5), history('1', 1)], {}, true);
  expect(model.fileCount).toBe(2);
  expect(model.continuing.map(row => row.media.id)).toEqual(['2', '1']);
  expect(model.featured?.media.id).toBe('2');
});

test('completed newest record suppresses stale resume and invalid numeric values cannot become hero', () => {
  const model = buildHomeViewModel([media('1'), media('2'), media('3')], [history('1', 1), history('1', 2, 100), history('2', 3, NaN), {...history('3', 4), durationMs: Infinity}], {}, true);
  expect(model.continuing).toEqual([]);
});

test('showContinue preference hides all resumes without changing data or recent works', () => {
  const files = [media('1')]; const records = [history('1')];
  const before = JSON.stringify({files, records});
  expect(buildHomeViewModel(files, records, {}, false).featured).toBeUndefined();
  expect(buildHomeViewModel(files, records, {}, false).recentWorks).toHaveLength(1);
  expect(JSON.stringify({files, records})).toBe(before);
});

test('counts complete library before limiting recent works and sorts by newest import', () => {
  const files = Array.from({length: 12}, (_, i) => media(String(i + 1), i));
  const model = buildHomeViewModel(files, [], {}, true);
  expect(model.workCount).toBe(12);
  expect(model.recentWorks).toHaveLength(8);
  expect(model.recentWorks[0].representative.id).toBe('12');
});

test('groups only confirmed episodes and preserves unconfirmed rows and missing poster fallback', () => {
  const files = [media('1', 1), media('2', 3), media('3', 2)];
  const subject: AnimeSubject = {id: 42, type: 2, name: 'Show', nameCn: '作品', summary: '', date: '', platform: 'TV', totalEpisodes: 12, score: null, rank: null, aliases: [], posterUrl: null};
  const records = Object.fromEntries(files.map(item => [item.id, {mediaId: item.id, query: 'Show', status: 'matched', updatedAtMs: 1, matcherVersion: ANIME_MATCHER_VERSION, mediaFingerprint: animeMediaFingerprint(item), subject, candidates: [], manual: true}])) as Record<string, AnimeMetadataRecord>;
  records['3'] = {...records['3'], status: 'needsReview', subject: null};
  const model = buildHomeViewModel(files, [], records, true);
  expect(model.workCount).toBe(2);
  expect(model.fileCount).toBe(3);
  expect(model.recentWorks[0].files.map(item => item.id)).toEqual(['1', '2']);
  expect(model.recentWorks[0].posterUrl).toBeNull();
  expect(model.recentWorks[1].kind).toBe('media');
});


test('floating controls remain available outside visible home resumes, including work details', () => {
  const files = ['1', '2', '3', '4'].map(id => media(id));
  const rows = files.map((item, index) => history(item.id, 10 - index));
  const model = buildHomeViewModel(files, rows, {}, true);
  expect(homeReplacesMiniPlayer(model, '1', true)).toBe(true);
  expect(homeReplacesMiniPlayer(model, '4', true)).toBe(false);
  expect(homeReplacesMiniPlayer(model, '1', false)).toBe(false);
  expect(homeReplacesMiniPlayer(buildHomeViewModel(files, rows, {}, false), '1', true)).toBe(false);
});

test('same timestamp duplicates deterministically retain the first record without mutation', () => {
  const rows = [history('1', 10, 25), history('1', 10, 75)];
  expect(buildHomeViewModel([media('1')], rows, {}, true).featured?.record.positionMs).toBe(25);
  expect(rows.map(row => row.positionMs)).toEqual([25, 75]);
});
