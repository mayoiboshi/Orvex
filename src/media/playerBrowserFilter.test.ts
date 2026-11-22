import {createPlayerBrowserPredicate, playerBrowserMediaTitle} from './playerBrowserFilter';
import type {ImportedMedia, PlaybackRecord} from './libraryState';
import type {AnimeMetadataRecord} from '../metadata/animeModels';

const media: ImportedMedia[] = [1, 2, 3].map(n => ({id: `m${n}`, name: `Example.S01E0${n}.mkv`, relativePath: `Imports/m${n}/file`, importedAtMs: n}));
const record = {mediaId: 'm1', status: 'matched', manual: true, query: 'Example', updatedAtMs: 1, matcherVersion: 1,
  candidates: [], subject: {id: 42, type: 2, name: 'Example', nameCn: '星空物语', aliases: [], images: {}, tags: []}} as unknown as AnimeMetadataRecord;

test('matches trimmed case-insensitive filename and confirmed metadata episode title', () => {
  expect(media.filter(createPlayerBrowserPredicate([], '  s01e02  ', false, {}))).toEqual([media[1]]);
  expect(playerBrowserMediaTitle(media[0], {m1: record})).toBe('星空物语 · 第 1 集');
  expect(media.filter(createPlayerBrowserPredicate([], '星空', false, {m1: record}))).toEqual([media[0]]);
  expect(media.filter(createPlayerBrowserPredicate([], '第 1 集', false, {m1: record}))).toEqual([media[0]]);
  expect(media.filter(createPlayerBrowserPredicate([], '星空', false, {m1: {...record, status: 'needsReview'}}))).toEqual([]);
});

test('unplayed means no record, including position zero and completed history', () => {
  const history: PlaybackRecord[] = [{mediaId: 'm1', positionMs: 0, durationMs: 120000, updatedAtMs: 1},
    {mediaId: 'm2', positionMs: 120000, durationMs: 120000, updatedAtMs: 2}];
  expect(media.filter(createPlayerBrowserPredicate(history, 'example', true, {}))).toEqual([media[2]]);
  expect(media.filter(createPlayerBrowserPredicate(history, 's01e01', true, {}))).toEqual([]);
  expect(media.filter(createPlayerBrowserPredicate(history, '  ', false, {}))).toEqual(media);
  const original = media.slice();
  const indexed = media.map((item, index) => ({item, index})).filter(({item}) => createPlayerBrowserPredicate(history, '', true, {})(item));
  expect(indexed).toEqual([{item: media[2], index: 2}]);
  expect(media).toEqual(original);
});
