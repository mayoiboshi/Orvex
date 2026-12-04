import {
  addImportedMedia,
  checkpointPlayback,
  emptyLibraryState,
  isContinuingPlayback,
  parseLibraryState,
  type PlaybackRecord,
  type ImportedMedia,
} from '../src/media/libraryState';
import AsyncStorage from '@react-native-async-storage/async-storage';
import {
  LibraryStorageProtectionError,
  loadLibrary,
  resetLibraryRecords,
  saveLibrary,
} from '../src/media/libraryStore';

const media: ImportedMedia = {
  id: '0f295abd-1e46-49c2-998c-18c80f08e492',
  relativePath: 'Imports/0f295abd-1e46-49c2-998c-18c80f08e492/电影 样片.mkv',
  name: '电影 样片.mkv',
  importedAtMs: 100,
};

describe('library state schema v1', () => {
  beforeEach(async () => {
    await AsyncStorage.clear();
  });

  it('only treats a positive position before the duration as continuing', () => {
    const base: PlaybackRecord = {
      mediaId: media.id,
      positionMs: 1,
      durationMs: 100,
      updatedAtMs: 1,
    };

    expect(isContinuingPlayback(base)).toBe(true);
    expect(isContinuingPlayback({...base, positionMs: 0})).toBe(false);
    expect(isContinuingPlayback({...base, positionMs: base.durationMs})).toBe(false);
    expect(isContinuingPlayback({...base, positionMs: base.durationMs + 1})).toBe(false);
  });

  it('round trips the persistent catalog and isolates malformed rows on read', async () => {
    await saveLibrary({...emptyLibraryState(), media: [media]});
    expect((await loadLibrary()).media).toEqual([media]);

    await AsyncStorage.setItem(
      '@orvex/library/v1',
      JSON.stringify({schemaVersion: 1, media: [media, {...media, id: ''}], history: []}),
    );
    expect((await loadLibrary()).media).toEqual([media]);
  });

  it('keeps valid rows while isolating damaged rows', () => {
    const state = parseLibraryState({
      schemaVersion: 1,
      media: [
        media,
        {...media, id: 'bad-path', relativePath: 'Imports/../video.mkv'},
        {...media, id: 'a1b31a20-1421-4f6f-a891-3900b8065fa1'},
      ],
      history: [
        {mediaId: media.id, positionMs: 1_500, durationMs: 10_000, updatedAtMs: 5},
        {mediaId: 'missing', positionMs: 10, durationMs: 100, updatedAtMs: 4},
        {mediaId: media.id, positionMs: 11_000, durationMs: 10_000, updatedAtMs: 6},
      ],
    });

    expect(state.media).toEqual([media]);
    expect(state.history).toEqual([
      {mediaId: media.id, positionMs: 1_500, durationMs: 10_000, updatedAtMs: 5},
    ]);
  });

  it('updates media identity without merging same-title files', () => {
    const second: ImportedMedia = {
      ...media,
      id: 'a1b31a20-1421-4f6f-a891-3900b8065fa1',
      relativePath: 'Imports/a1b31a20-1421-4f6f-a891-3900b8065fa1/电影 样片.mkv',
      importedAtMs: 200,
    };

    const state = addImportedMedia(addImportedMedia(emptyLibraryState(), media), second);

    expect(state.media.map(item => item.id)).toEqual([second.id, media.id]);
  });

  it('orders and limits history to 100 entries and resets completed playback', () => {
    const items: ImportedMedia[] = Array.from({length: 102}, (_, index) => {
      const id = `00000000-0000-4000-8000-${String(index).padStart(12, '0')}`;
      return {
        id,
        relativePath: `Imports/${id}/movie-${index}.mkv`,
        name: `movie-${index}.mkv`,
        importedAtMs: index,
      };
    });
    const state = items.reduce(addImportedMedia, emptyLibraryState());
    const withHistory = items.reduce(
      (current, item, index) =>
        checkpointPlayback(current, {
          mediaId: item.id,
          positionMs: index * 1_000,
          durationMs: 200_000,
          updatedAtMs: index,
        }),
      state,
    );

    expect(withHistory.history).toHaveLength(100);
    expect(withHistory.history[0].updatedAtMs).toBe(101);

    const completed = checkpointPlayback(withHistory, {
      mediaId: items[101].id,
      positionMs: 200_000,
      durationMs: 200_000,
      updatedAtMs: 500,
      ended: true,
    });
    expect(completed.history[0].positionMs).toBe(0);
  });

  it('refuses to treat corrupt JSON as empty or overwrite it until explicitly reset', async () => {
    const rawCorrupt = '{not valid json';
    await AsyncStorage.setItem('@orvex/library/v1', rawCorrupt);

    await expect(loadLibrary()).rejects.toMatchObject({
      name: 'LibraryStorageProtectionError',
      reason: 'corruptSnapshot',
    });
    await expect(saveLibrary({...emptyLibraryState(), media: [media]})).rejects.toBeInstanceOf(
      LibraryStorageProtectionError,
    );
    expect(await AsyncStorage.getItem('@orvex/library/v1')).toBe(rawCorrupt);

    await resetLibraryRecords();
    expect(await loadLibrary()).toEqual(emptyLibraryState());
    await saveLibrary({...emptyLibraryState(), media: [media]});
    expect((await loadLibrary()).media).toEqual([media]);
  });

  it('refuses to treat unsupported schema payloads as empty or overwrite them until explicitly reset', async () => {
    for (const rawUnsupported of [
      JSON.stringify({schemaVersion: 2, media: [], history: []}),
      '[]',
    ]) {
      await AsyncStorage.setItem('@orvex/library/v1', rawUnsupported);

      await expect(loadLibrary()).rejects.toMatchObject({
        name: 'LibraryStorageProtectionError',
        reason: 'unsupportedSchema',
      });
      await expect(saveLibrary({...emptyLibraryState(), media: [media]})).rejects.toBeInstanceOf(
        LibraryStorageProtectionError,
      );
      expect(await AsyncStorage.getItem('@orvex/library/v1')).toBe(rawUnsupported);

      await resetLibraryRecords();
      expect(await loadLibrary()).toEqual(emptyLibraryState());
    }
  });

  it('rejects structurally incomplete v1 library snapshots lacking media or history arrays', async () => {
    const incomplete = JSON.stringify({schemaVersion: 1});
    await AsyncStorage.setItem('@orvex/library/v1', incomplete);

    await expect(loadLibrary()).rejects.toMatchObject({
      name: 'LibraryStorageProtectionError',
      reason: 'corruptSnapshot',
    });
    await expect(saveLibrary({...emptyLibraryState(), media: [media]})).rejects.toBeInstanceOf(
      LibraryStorageProtectionError,
    );
    expect(await AsyncStorage.getItem('@orvex/library/v1')).toBe(incomplete);
  });
});
