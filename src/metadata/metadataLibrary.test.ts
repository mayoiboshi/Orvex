import type {ImportedMedia} from '../media/libraryState';
import type {AnimeMetadataRecord, AnimeSubject} from './animeModels';
import {ANIME_MATCHER_VERSION, animeMediaFingerprint} from './metadataMatcher';
import {buildAnimeLibraryWorks, buildRecentWorks, filterAnimeLibraryMedia, getConfirmedAnimeSubject} from './metadataLibrary';

const media = (id: string, name: string, importedAtMs: number): ImportedMedia => ({
  id: `00000000-0000-4000-8000-${id.padStart(12, '0')}`,
  relativePath: `Imports/${id}/${name}`, name, importedAtMs,
});

function subject(id = 42, overrides: Partial<AnimeSubject> = {}): AnimeSubject {
  return {
    id, type: 2, name: `Show ${id}`, nameCn: `作品 ${id}`, summary: '', date: '2024-01-01',
    platform: 'TV', totalEpisodes: 24, score: null, rank: null, aliases: [],
    posterUrl: 'https://lain.bgm.tv/pic/subject/l/42.jpg', ...overrides,
  };
}

function record(item: ImportedMedia, linked: AnimeSubject, options: Partial<AnimeMetadataRecord> = {}): AnimeMetadataRecord {
  return {
    mediaId: item.id, query: 'Show', status: 'matched', updatedAtMs: item.importedAtMs,
    matcherVersion: ANIME_MATCHER_VERSION, mediaFingerprint: animeMediaFingerprint(item),
    subject: linked, candidates: [], manual: true, ...options,
  };
}

describe('subject-backed library selectors', () => {
  it('requires a current type-2 match, current matcher/query/fingerprint for automatic links, but permits manual rename', () => {
    const item = media('1', 'Show S01E01 (2024).mkv', 1);
    const original = subject();
    const automatic = record(item, original, {manual: false});
    expect(getConfirmedAnimeSubject(item, {[item.id]: automatic})).toEqual(original);
    expect(getConfirmedAnimeSubject(item, {[item.id]: {...automatic, matcherVersion: 0}})).toBeNull();
    expect(getConfirmedAnimeSubject(item, {[item.id]: {...automatic, query: 'Other'}})).toBeNull();
    expect(getConfirmedAnimeSubject(item, {[item.id]: {...automatic, mediaFingerprint: 'old-season'}})).toBeNull();
    expect(getConfirmedAnimeSubject(item, {[item.id]: {...automatic, subject: subject(7, {type: 1})}})).toBeNull();
    const renamed = media('1', 'Renamed S02E03 (2025).mkv', 2);
    expect(getConfirmedAnimeSubject(renamed, {[item.id]: record(item, original)})).toEqual(original);
    expect(getConfirmedAnimeSubject(renamed, {[item.id]: automatic})).toBeNull();
  });

  it('groups eligible confirmed files by Bangumi ID across seasons, keeps other IDs separate and preserves latest-import ties', () => {
    const files = [
      media('1', 'Show S02E02.mkv', 30),
      media('2', 'Show S01E03.mkv', 30),
      media('3', 'Show S01E01.mkv', 10),
      media('4', 'Show S02E01.mkv', 15),
      media('5', 'Show S01E01.mkv', 40),
    ];
    const records: Record<string, AnimeMetadataRecord> = {
      [files[0].id]: record(files[0], subject()),
      [files[1].id]: record(files[1], subject()),
      [files[2].id]: record(files[2], subject()),
      [files[3].id]: record(files[3], subject()),
      [files[4].id]: record(files[4], subject(99)),
    };
    const works = buildAnimeLibraryWorks(files, records);
    expect(works).toHaveLength(2);
    const firstWork = works.find(work => work.key === 'bangumi:42')!;
    expect(firstWork.seasons).toEqual([1, 2]);
    expect(firstWork.files.map(item => item.id)).toEqual([files[2].id, files[1].id, files[3].id, files[0].id]);
    expect(firstWork.representative.id).toBe(files[0].id);
    expect(works.find(work => work.key === 'bangumi:99')?.files).toEqual([files[4]]);
  });

  it('keeps files without explicit episode syntax as UUID rows, alongside movies and unconfirmed files', () => {
    const known = media('1', 'Show - 02.mkv', 1);
    const unknownA = media('2', 'Show OVA.mkv', 2);
    const unknownB = media('3', 'Show Extra.mkv', 3);
    const movie = media('4', 'Show Movie.mkv', 4);
    const noMatch = media('5', 'Other - 01.mkv', 5);
    const files = [unknownA, known, unknownB, movie, noMatch];
    const records = {
      [known.id]: record(known, subject()),
      [unknownA.id]: record(unknownA, subject()),
      [unknownB.id]: record(unknownB, subject()),
      [movie.id]: record(movie, subject(7, {platform: '剧场版', totalEpisodes: 1})),
      [noMatch.id]: record(noMatch, subject(), {status: 'needsReview', subject: null, manual: false}),
    } satisfies Record<string, AnimeMetadataRecord>;
    const works = buildAnimeLibraryWorks(files, records);
    expect(works.find(work => work.key === 'bangumi:42')?.files).toEqual([known]);
    expect(works.find(work => work.key === `file:${unknownA.id}`)).toMatchObject({origin: 'bangumi', episodeBased: false, files: [unknownA]});
    expect(works.find(work => work.key === `file:${unknownB.id}`)).toMatchObject({origin: 'bangumi', episodeBased: false, files: [unknownB]});
    expect(works.find(work => work.key === `file:${movie.id}`)).toMatchObject({origin: 'bangumi', episodeBased: false, files: [movie]});
    expect(works.find(work => work.key === `file:${noMatch.id}`)).toMatchObject({origin: 'local', subject: null, files: [noMatch]});
  });

  it('groups manually confirmed TV with unknown episode totals, keeps automatic unknown totals and movies separate, and accepts Conan syntax', () => {
    const manualTv = media('1', 'Show - 01.mkv', 1);
    const automaticTv = media('2', 'Show - 02.mkv', 2);
    const movie = media('3', 'Movie - 01.mkv', 3);
    const conan = media('4', 'Detective Conan 0615.mkv', 4);
    const records = {
      [manualTv.id]: record(manualTv, subject(42, {totalEpisodes: null, platform: 'TV'})),
      [automaticTv.id]: record(automaticTv, subject(43, {totalEpisodes: null, platform: 'TV'}), {manual: false}),
      [movie.id]: record(movie, subject(44, {totalEpisodes: null, platform: 'Movie'})),
      [conan.id]: record(conan, subject(45, {name: 'Detective Conan', totalEpisodes: 1000})),
    } satisfies Record<string, AnimeMetadataRecord>;
    const works = buildAnimeLibraryWorks([manualTv, automaticTv, movie, conan], records);
    expect(works.find(work => work.key === 'bangumi:42')).toMatchObject({episodeBased: true, files: [manualTv]});
    expect(works.find(work => work.key === `file:${automaticTv.id}`)).toMatchObject({episodeBased: false, files: [automaticTv]});
    expect(works.find(work => work.key === `file:${movie.id}`)).toMatchObject({episodeBased: false, files: [movie]});
    expect(works.find(work => work.key === 'bangumi:45')).toMatchObject({episodeBased: true, files: [conan]});
  });

  it('builds recent series across the full library before latest-import sort and eight-row limit', () => {
    const oldEpisode = media('1', 'Show S01E01.mkv', 1);
    const newestEpisode = media('2', 'Show S01E02.mkv', 100);
    const standalone = Array.from({length: 8}, (_, index) => media(String(index + 10), `Standalone ${index}.mkv`, 20 + index));
    const records = {
      [oldEpisode.id]: record(oldEpisode, subject()),
      [newestEpisode.id]: record(newestEpisode, subject()),
    };
    const recent = buildRecentWorks([...standalone, oldEpisode, newestEpisode], records, 8);
    expect(recent).toHaveLength(8);
    expect(recent[0]).toMatchObject({key: 'bangumi:42', kind: 'bangumi', latestImportedAtMs: 100, representative: newestEpisode});
    expect(recent[0].files).toEqual([oldEpisode, newestEpisode]);
    expect(recent.every(row => row.kind !== 'bangumi' || row.posterUrl === 'https://lain.bgm.tv/pic/subject/l/42.jpg')).toBe(true);
  });

  it('deduplicates repeated media UUIDs in work and recent selectors', () => {
    const item = media('1', 'Show S01E01.mkv', 10);
    const records = {[item.id]: record(item, subject())};
    expect(buildAnimeLibraryWorks([item, item], records)).toHaveLength(1);
    expect(buildAnimeLibraryWorks([item, item], records)[0].files).toEqual([item]);
    expect(buildRecentWorks([item, item], records)).toHaveLength(1);
  });

  it('searches confirmed subject names and aliases without exposing stale metadata to search', () => {
    const item = media('1', 'Local Show - 01.mkv', 10);
    const linked = subject(42, {name: 'Original Name', nameCn: '中文名', aliases: ['Alternate Title']});
    const records = {[item.id]: record(item, linked)};
    expect(filterAnimeLibraryMedia([item], [], 'alternate title', false, records)).toEqual([item]);
    expect(filterAnimeLibraryMedia([item], [], '中文名', false, records)).toEqual([item]);
    const stale = {...record(item, linked, {manual: false}), mediaFingerprint: 'old'};
    expect(filterAnimeLibraryMedia([item], [], 'alternate title', false, {[item.id]: stale})).toEqual([]);
  });
});

describe('opt-in conservative local episode works', () => {
  const grouped = (files: ImportedMedia[], records: Record<string, AnimeMetadataRecord> = {}) =>
    buildAnimeLibraryWorks(files, records, {groupLocalEpisodes: true});
  it('groups separately imported Conan 0614/0615 only when opted in, with unchanged IDs', () => {
    const files = [media('601', 'Detective Conan 0615.mkv', 1), media('602', 'Detective Conan 0614.mkv', 2)];
    expect(buildAnimeLibraryWorks(files, {})).toHaveLength(2);
    const works = grouped(files);
    expect(works).toHaveLength(1);
    expect(works[0]).toMatchObject({origin: 'local', subject: null, episodeBased: true, title: 'Detective Conan'});
    expect(works[0].key).toMatch(/^local-episodes:/);
    expect(works[0].files.map(row => row.id)).toEqual([files[1].id, files[0].id]);
    expect(grouped([...files].reverse())[0].key).toBe(works[0].key);
  });
  it('keeps explicit seasons and years separate, including year after episode', () => {
    const files = ['Show S01E01 (2024)', 'Show S01E02 (2024)', 'Show S02E01 (2024)', 'Show S02E02 (2024)', 'Show S01E01 (2025)', 'Show S01E02 (2025)']
      .map((name, index) => media(String(610 + index), `${name}.mkv`, index));
    expect(grouped(files).map(work => work.files.length)).toEqual([2, 2, 2]);
    expect(grouped([media('617', 'Show S01E01.mkv', 1), media('618', 'Show E02.mkv', 2)])).toHaveLength(2);
  });
  it('excludes movie and special markers even after episode, episode zero and season zero', () => {
    for (const suffix of [' Movie', ' 劇場版', ' OVA', ' Special', ' SP']) {
      expect(grouped([media('620', `Show E01${suffix}.mkv`, 1), media('621', `Show E02${suffix}.mkv`, 2)]).every(work => !work.episodeBased)).toBe(true);
    }
    expect(grouped([media('620', 'Show S00E01.mkv', 1), media('621', 'Show S00E02.mkv', 2)]).every(work => !work.episodeBased)).toBe(true);
    expect(grouped([media('620', 'Show E00.mkv', 1), media('621', 'Show E01.mkv', 2)])).toHaveLength(2);
  });
  it('does not merge ambiguous duplicate episode numbers or language aliases', () => {
    expect(grouped(['Show E01.mkv', 'Show E01.mp4', 'Show E02.mkv'].map((name, i) => media(String(630+i), name, i)))).toHaveLength(3);
    expect(grouped([media('630', '名侦探柯南 0614.mkv', 1), media('631', 'Detective Conan 0615.mkv', 2)])).toHaveLength(2);
  });
  it('groups only within each known direct folder, never with unscoped imports', () => {
    const files = ['one', 'two'].flatMap((path, index) => [1, 2].map(ep => ({...media(String(640+index*2+ep), `Show E0${ep}.mkv`, ep),
      sourceKind: 'folder' as const, folderRootId: 'root', folderPath: `${path}/Show E0${ep}.mkv`})));
    files.push({...media('649', 'Show E03.mkv', 3), sourceKind: 'folder', folderRootId: 'other-root', folderPath: 'one/Show E03.mkv'});
    const works = grouped([...files, media('650', 'Show E04.mkv', 4)]);
    expect(works.filter(work => work.episodeBased)).toHaveLength(2);
    expect(works.filter(work => !work.episodeBased)).toHaveLength(2);
  });
  it('confirmed metadata always wins, including a confirmed movie', () => {
    const files = [media('661', 'Show E01.mkv', 1), media('662', 'Show E02.mkv', 2), media('663', 'Show E03.mkv', 3)];
    const records = {[files[0].id]: record(files[0], subject(77, {platform: '剧场版'}))};
    const works = grouped(files, records);
    expect(works.find(work => work.subject?.id === 77)?.files).toEqual([files[0]]);
    expect(works.find(work => work.origin === 'local')?.files).toEqual(files.slice(1));
  });

  it('groups unmatched local episodes in recent works when opted in, including underscore releases', () => {
    const ep1 = media('671', '[Group]_Detective_Conan_-_0722.mkv', 10);
    const ep2 = media('672', 'Detective Conan 0723.mkv', 20);
    const single = media('673', 'Standalone.mkv', 30);
    expect(buildRecentWorks([ep1, ep2, single], {}, 8)).toHaveLength(3);
    const recent = buildRecentWorks([ep1, ep2, single], {}, 8, {groupLocalEpisodes: true});
    expect(recent).toHaveLength(2);
    const conan = recent.find(row => row.kind === 'local');
    expect(conan).toMatchObject({title: 'Detective Conan', subject: null, latestImportedAtMs: 20, representative: ep2});
    expect(conan?.files.map(item => item.id)).toEqual([ep1.id, ep2.id]);
  });
});
