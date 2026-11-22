import { filterLibraryMedia } from '../src/media/libraryFilters';
import type { ImportedMedia, PlaybackRecord } from '../src/media/libraryState';

const media: ImportedMedia[] = [
  {
    id: '0f295abd-1e46-49c2-998c-18c80f08e492',
    relativePath: 'Imports/0f295abd-1e46-49c2-998c-18c80f08e492/海边日记.mkv',
    name: '海边日记.mkv',
    importedAtMs: 100,
  },
  {
    id: 'a1b31a20-1421-4f6f-a891-3900b8065fa1',
    relativePath: 'Imports/a1b31a20-1421-4f6f-a891-3900b8065fa1/星际漫游.mkv',
    name: '星际漫游.mkv',
    importedAtMs: 200,
  },
];

describe('library filters', () => {
  it('keeps media without history when only unplayed is enabled', () => {
    expect(filterLibraryMedia(media, [], '', true)).toEqual(media);
  });

  it('treats any playback record as played, including reset completed progress', () => {
    const completed: PlaybackRecord = {
      mediaId: media[0].id,
      positionMs: 0,
      durationMs: 10_000,
      updatedAtMs: 1_000,
    };

    expect(filterLibraryMedia(media, [completed], '', true)).toEqual([
      media[1],
    ]);
  });

  it('combines the raw filename query with the unplayed filter', () => {
    const history: PlaybackRecord[] = [
      {
        mediaId: media[0].id,
        positionMs: 3_000,
        durationMs: 10_000,
        updatedAtMs: 1_000,
      },
    ];

    expect(filterLibraryMedia(media, history, '星际', true)).toEqual([
      media[1],
    ]);
    expect(filterLibraryMedia(media, history, '海边', true)).toEqual([]);
    expect(filterLibraryMedia(media, history, '海边', false)).toEqual([
      media[0],
    ]);
  });

  it('matches both the raw release filename and its derived episode label', () => {
    const release: ImportedMedia = {
      id: 'bd9a9fd9-0da7-4b51-8f23-24a54834afe7',
      relativePath:
        'Imports/bd9a9fd9-0da7-4b51-8f23-24a54834afe7/Show - 01 [1080p].mkv',
      name: 'Show - 01 [1080p].mkv',
      importedAtMs: 300,
    };

    expect(filterLibraryMedia([release], [], '第 1 集', true)).toEqual([
      release,
    ]);
    expect(
      filterLibraryMedia([release], [], 'Show - 01 [1080p].mkv', true),
    ).toEqual([release]);

    const history: PlaybackRecord[] = [
      {
        mediaId: release.id,
        positionMs: 0,
        durationMs: 10_000,
        updatedAtMs: 1_000,
      },
    ];
    expect(filterLibraryMedia([release], history, '第 1 集', true)).toEqual([]);
    expect(filterLibraryMedia([release], history, '第 1 集', false)).toEqual([
      release,
    ]);
  });
});
