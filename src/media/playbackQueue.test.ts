import type {ImportedMedia} from './libraryState';
import {nextExplicitEpisodeIndex, resolveAutoNextIndex} from './playbackQueue';

const media = (id: number, name: string): ImportedMedia => ({
  id: `media-${id}`,
  relativePath: `Imports/${String(id).padStart(8, '0')}-0000-4000-8000-000000000000/${name}`,
  name,
  importedAtMs: id,
});

describe('confirmed work playback queue', () => {
  it('advances only to the immediate, explicit next episode', () => {
    const queue = [
      media(1, 'Show S01E01.mkv'),
      media(2, 'Show S01E02.mkv'),
      media(3, 'Show S01E04.mkv'),
    ];
    expect(nextExplicitEpisodeIndex(queue, 0)).toBe(1);
    expect(nextExplicitEpisodeIndex(queue, 1)).toBeNull();
    expect(nextExplicitEpisodeIndex(queue, 2)).toBeNull();
  });

  it('permits a season boundary only at the next season episode 1', () => {
    const queue = [
      media(1, 'Show S01E12.mkv'),
      media(2, 'Show S03E01.mkv'),
    ];
    expect(nextExplicitEpisodeIndex(queue, 0)).toBeNull();
    expect(nextExplicitEpisodeIndex([
      media(3, 'Show S01E12.mkv'),
      media(4, 'Show S02E01.mkv'),
    ], 0)).toBe(1);
  });

  it('refuses ambiguous duplicate episode numbers and missing episode numbers', () => {
    const duplicates = [
      media(1, 'Show - 01.mkv'),
      media(2, 'Show - 02.mkv'),
      media(3, 'Show - 02.mp4'),
    ];
    expect(nextExplicitEpisodeIndex(duplicates, 0)).toBeNull();
    expect(nextExplicitEpisodeIndex([media(4, 'Show.mkv'), media(5, 'Show - 02.mkv')], 0)).toBeNull();
  });

  it('never chains episodes across different work titles in a mixed folder', () => {
    const mixed = [
      media(1, 'Alpha S01E01.mkv'),
      media(2, 'Beta S01E02.mkv'),
      media(3, 'Alpha S01E02.mkv'),
    ];
    expect(nextExplicitEpisodeIndex(mixed, 0)).toBeNull();
    expect(nextExplicitEpisodeIndex([media(1, 'Alpha E01.mkv'), media(2, 'Beta E02.mkv')], 0)).toBeNull();
  });

  it('resolveAutoNextIndex advances sequentially for remote/collection queues and same-folder directories', () => {
    const bareRemote = [
      {...media(1, '第一话.mkv'), sourceKind: 'remote' as const},
      {...media(2, '第二话.mkv'), sourceKind: 'remote' as const},
    ];
    expect(resolveAutoNextIndex(bareRemote, 0, {queueKind: 'collection', isRemote: true})).toBe(1);
    expect(resolveAutoNextIndex(bareRemote, 0, {isRemote: true})).toBe(1);
    expect(resolveAutoNextIndex(bareRemote, 1, {queueKind: 'collection', isRemote: true})).toBeNull();

    const sameDir = [
      {...media(3, '01.mkv'), sourceKind: 'folder' as const, folderRootId: 'root-1', folderPath: 'Season1/01.mkv'},
      {...media(4, '02.mkv'), sourceKind: 'folder' as const, folderRootId: 'root-1', folderPath: 'Season1/02.mkv'},
    ];
    expect(resolveAutoNextIndex(sameDir, 0, {queueKind: 'folder-directory'})).toBe(1);

    const diffDir = [
      {...media(5, '01.mkv'), sourceKind: 'folder' as const, folderRootId: 'root-1', folderPath: 'Season1/01.mkv'},
      {...media(6, '02.mkv'), sourceKind: 'folder' as const, folderRootId: 'root-1', folderPath: 'Season2/02.mkv'},
    ];
    expect(resolveAutoNextIndex(diffDir, 0, {queueKind: 'folder-directory'})).toBeNull();
  });
});
