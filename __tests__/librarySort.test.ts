import { sortLibraryMedia } from '../src/media/librarySort';
import { filterLibraryMedia } from '../src/media/libraryFilters';
import type { ImportedMedia, PlaybackRecord } from '../src/media/libraryState';

const media = (
  id: string,
  name: string,
  importedAtMs: number,
): ImportedMedia => ({
  id,
  name,
  importedAtMs,
  relativePath: `Imports/${id}/${name}`,
});

describe('library sorting', () => {
  it('defaults to recently added in descending order', () => {
    const items = [
      media('00000000-0000-4000-8000-000000000001', 'Older.mkv', 10),
      media('00000000-0000-4000-8000-000000000002', 'Newer.mkv', 30),
      media('00000000-0000-4000-8000-000000000003', 'Middle.mkv', 20),
    ];

    expect(sortLibraryMedia(items).map(item => item.name)).toEqual([
      'Newer.mkv',
      'Middle.mkv',
      'Older.mkv',
    ]);
  });

  it('uses natural numeric ordering for names and supports both directions', () => {
    const items = [
      media('00000000-0000-4000-8000-000000000001', 'Show 10.mkv', 10),
      media('00000000-0000-4000-8000-000000000002', 'Show 2.mkv', 20),
      media(
        '00000000-0000-4000-8000-000000000003',
        'Show 999999999999999999999999999999.mkv',
        30,
      ),
    ];

    expect(sortLibraryMedia(items, 'name').map(item => item.name)).toEqual([
      'Show 2.mkv',
      'Show 10.mkv',
      'Show 999999999999999999999999999999.mkv',
    ]);
    expect(
      sortLibraryMedia(items, 'name', true).map(item => item.name),
    ).toEqual([
      'Show 999999999999999999999999999999.mkv',
      'Show 10.mkv',
      'Show 2.mkv',
    ]);
  });

  it('keeps duplicate names stable in their incoming order', () => {
    const duplicates = [
      media('00000000-0000-4000-8000-000000000001', 'Same.mkv', 10),
      media('00000000-0000-4000-8000-000000000002', 'Same.mkv', 30),
      media('00000000-0000-4000-8000-000000000003', 'Same.mkv', 20),
    ];

    expect(sortLibraryMedia(duplicates, 'name').map(item => item.id)).toEqual(
      duplicates.map(item => item.id),
    );
  });

  it('sorts the search and unplayed subset without restoring filtered rows', () => {
    const items = [
      media('00000000-0000-4000-8000-000000000001', 'Show 10.mkv', 10),
      media('00000000-0000-4000-8000-000000000002', 'Show 2.mkv', 20),
      media('00000000-0000-4000-8000-000000000003', 'Show 3.mkv', 30),
      media('00000000-0000-4000-8000-000000000004', 'Other 1.mkv', 40),
    ];
    const history: PlaybackRecord[] = [
      {
        mediaId: items[2].id,
        positionMs: 0,
        durationMs: 100,
        updatedAtMs: 1,
      },
    ];
    const matchingUnplayed = filterLibraryMedia(items, history, 'Show', true);

    expect(
      sortLibraryMedia(matchingUnplayed, 'name').map(item => item.name),
    ).toEqual(['Show 2.mkv', 'Show 10.mkv']);
  });
});
