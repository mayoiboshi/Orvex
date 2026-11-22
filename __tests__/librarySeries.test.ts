import {
  groupLibraryWorks,
  sortLibraryWorks,
} from '../src/media/librarySeries';
import type { ImportedMedia } from '../src/media/libraryState';

const media = (
  id: string,
  name: string,
  importedAtMs: number,
): ImportedMedia => ({
  id: `00000000-0000-4000-8000-${id.padStart(12, '0')}`,
  relativePath: `Imports/00000000-0000-4000-8000-${id.padStart(
    12,
    '0',
  )}/${name}`,
  name,
  importedAtMs,
});

describe('derived library works', () => {
  it('groups only titled episode files and sorts episodes while retaining duplicate copies', () => {
    const files = [
      media('1', 'Show - 10.mkv', 10),
      media('2', 'Show - 02.mkv', 20),
      media('3', 'Show - 02.mkv', 30),
      media('4', 'Standalone.mkv', 40),
      media('5', '01.mkv', 50),
    ];

    const works = groupLibraryWorks(files);
    const series = works.find(work => work.episodeBased)!;
    expect(series.files.map(item => item.id)).toEqual([
      files[1].id,
      files[2].id,
      files[0].id,
    ]);
    expect(series.representative.id).toBe(files[2].id);
    expect(works.filter(work => !work.episodeBased)).toHaveLength(2);
  });

  it('isolates seasons and years and sorts works by their latest import', () => {
    const files = [
      media('1', 'Show S01E01.mkv', 10),
      media('2', 'Show S02E01.mkv', 20),
      media('3', 'Show (2024) - 01.mkv', 30),
      media('4', 'Show (2025) - 02.mkv', 40),
    ];

    const works = groupLibraryWorks(files);
    expect(works).toHaveLength(4);
    expect(
      sortLibraryWorks(works, 'added', true).map(
        work => work.representative.id,
      ),
    ).toEqual([files[3].id, files[2].id, files[1].id, files[0].id]);
  });

  it('requires explicit episode syntax and treats season 1 as the default season', () => {
    const files = [
      media('1', 'Show S01E01.mkv', 10),
      media('2', 'Show - 02.mkv', 20),
      media('3', '[Fansub][Show][03].mkv', 30),
      media('4', 'Show EP04.mkv', 40),
      media('5', 'Show 第5集.mkv', 50),
      media('6', 'Show S02E06.mkv', 60),
      media('7', 'The 100.mkv', 70),
      media('8', 'The 101.mkv', 80),
      media('9', 'Show 07.mkv', 90),
    ];

    const works = groupLibraryWorks(files);
    const firstSeason = works.find(
      work => work.episodeBased && work.season === undefined,
    );
    expect(firstSeason?.files.map(item => item.id)).toEqual(
      files.slice(0, 5).map(item => item.id),
    );
    expect(
      works.find(work => work.episodeBased && work.season === 2)?.files,
    ).toHaveLength(1);
    expect(
      works
        .filter(work => !work.episodeBased)
        .map(work => work.representative.id),
    ).toEqual([files[6].id, files[7].id, files[8].id]);
    expect(
      works.find(work => work.representative.id === files[6].id)?.title,
    ).toBe('The 100');
    expect(
      works.find(work => work.representative.id === files[8].id)?.title,
    ).toBe('Show 07');
  });
});
