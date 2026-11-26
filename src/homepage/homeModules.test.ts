import {defaultHomeModules, projectHomeModules, homeMediaType, type HomeModule} from './homeModules';
import type {ImportedMedia, PlaybackRecord} from '../media/libraryState';
import type {AnimeMetadataRecord, AnimeSubject} from '../metadata/animeModels';
const file = (id: string, extra: Partial<ImportedMedia> = {}): ImportedMedia => ({id, name: `Show S01E0${id}.mkv`, relativePath: '', importedAtMs: Number(id), ...extra});
const record = (id: string, positionMs = 50, updatedAtMs = 10): PlaybackRecord => ({mediaId: id, positionMs, durationMs: 100, updatedAtMs});
const subject = (extra: Partial<AnimeSubject> = {}): AnimeSubject => ({id: 1, type: 2, name: 'Show', nameCn: '', summary: '', date: '', platform: 'TV', totalEpisodes: 12, score: 8, rank: null, aliases: [], posterUrl: null, ...extra});
const match = (id: string, sub = subject()): AnimeMetadataRecord => ({mediaId: id, query: 'Show', status: 'matched', updatedAtMs: 1, matcherVersion: 0, subject: sub, candidates: [], manual: true});
const smart = (filters: HomeModule['filters']): HomeModule => ({id: 'custom-a', kind: 'smart', name: '分类', visible: true, filters});
const project = (media: ImportedMedia[], history: PlaybackRecord[] = [], records: Record<string, AnimeMetadataRecord> = {}, modules = defaultHomeModules()) => projectHomeModules(media, history, records, modules);

test('single and grouped works appear exactly once, before and after match, without mutating files', () => {
  const files = [file('1'), file('2'), file('3', {name: 'Movie.mkv'})];
  expect(project(files)[0].total).toBe(3);
  const before = JSON.stringify(files);
  const rows = project([...files, files[0]], [], {'1': match('1'), '2': match('2')});
  expect(rows[0].items.map(item => item.key)).toEqual(['media:3', 'bangumi:1']);
  expect(rows[0].items[1].files.map(item => item.id)).toEqual(['1', '2']);
  expect(JSON.stringify(files)).toBe(before);
});
test('only meaningful start history counts; completed is watched, zero/invalid/missing/unavailable are not', () => {
  const files = ['1', '2', '3', '4', '5', '6'].map(id => file(id));
  files[5].available = false;
  const rows = project(files, [record('1', 100), record('2', 0), record('3', NaN), record('4', 50, -1), record('5', 101), record('6'), record('missing')]);
  expect(rows[1].items.map(item => item.representative.id)).toEqual(['1']);
  expect(rows[2].items.map(item => item.representative.id)).toEqual(['5', '4', '3', '2']);
  expect(rows[0].total).toBe(5);
});
test('unwatched series requires every episode unstarted; zero/invalid newer record cannot erase valid start', () => {
  const rows = project([file('1'), file('2')], [record('1'), record('1', 0, 20)], {'1': match('1'), '2': match('2')});
  expect(rows[1].total).toBe(1); expect(rows[2].total).toBe(0);
});
test('smart AND applies to the same file, then retains full work queue and work count', () => {
  const files = [file('1', {sourceKind: 'folder'}), file('2')];
  const metadata = {'1': match('1'), '2': match('2')};
  const miss = smart({source: 'folder', type: 'series', watched: 'completed'});
  expect(project(files, [record('2', 100)], metadata, [miss])[0].total).toBe(0);
  const hit = smart({source: 'folder', type: 'series', watched: 'unwatched'});
  const row = project(files, [record('2', 100)], metadata, [hit])[0];
  expect(row.total).toBe(1); expect(row.items[0].files).toEqual(files);
});
test('rating excludes missing, zero, invalid/out of range, and unconfirmed/stale metadata', () => {
  const files = ['1', '2', '3', '4', '5', '6', '7'].map(id => file(id, {name: `${id}.mkv`}));
  const scores = [9, null, 0, NaN, Infinity, 11, 10];
  const records = Object.fromEntries(files.map((item, i) => [item.id, match(item.id, subject({score: scores[i], platform: '剧场版'}))]));
  records['7'].status = 'needsReview';
  expect(project(files, [], records)[3].items.map(item => item.representative.id)).toEqual(['1']);
});
test('types use explicit platform only; episode count and filename do not guess; score/title ties stable', () => {
  expect(homeMediaType(subject({platform: '', totalEpisodes: 99}))).toBe('unknown');
  expect(homeMediaType(subject({platform: ' 剧场版 '}))).toBe('movie');
  expect(homeMediaType(subject({platform: 'TV'}))).toBe('series');
  const files = [file('2', {name: 'B.mkv', importedAtMs: 2}), file('1', {name: 'A.mkv', importedAtMs: 2})];
  expect(project(files)[0].items.map(item => item.representative.id)).toEqual(['1', '2']);
  const stale = match('1'); stale.manual = false;
  expect(project(files, [], {'1': stale}, [smart({source: 'all', type: 'series', watched: 'all'})])[0].total).toBe(0);
});
test('cap follows count, empty and hidden modules preserve layout, source data not mutated', () => {
  const files = Array.from({length: 12}, (_, i) => file(String(i + 1)));
  const modules = defaultHomeModules(); modules[0].visible = false;
  const rows = project(files, [], {}, modules);
  expect(rows[0].total).toBe(12); expect(rows[0].items).toHaveLength(8); expect(rows[0].module.visible).toBe(false);
  expect(project([]).every(row => row.total === 0)).toBe(true);
});

test.each(['OVA', 'OAD', 'WEB'])('distribution format %s alone does not imply series, even with episode count', platform => {
  expect(homeMediaType(subject({platform, totalEpisodes: 1}))).toBe('unknown');
  expect(homeMediaType(subject({platform, totalEpisodes: 12}))).toBe('unknown');
});

test('EOF completed record resets position to 0 but keeps home module filters accurate', () => {
  const files = [file('done', {name: 'Ep01.mkv'})];
  const eofHistory = [{mediaId: 'done', positionMs: 0, durationMs: 1440_000, updatedAtMs: 100, completed: true}];
  const rows = project(files, eofHistory, {'done': match('done')}, [
    smart({source: 'all', type: 'series', watched: 'completed'}),
    smart({source: 'all', type: 'series', watched: 'unwatched'}),
  ]);
  expect(rows[0].total).toBe(1);
  expect(rows[1].total).toBe(0);
});
