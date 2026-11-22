import {
  addImportedMedia,
  isContinuingPlayback,
  checkpointPlayback,
  emptyLibraryState,
  parseLibraryState,
} from './libraryState';

const folderMedia = {
  id: '00000000-0000-4000-8000-000000000002',
  relativePath: 'Folders/00000000-0000-4000-8000-000000000001/00000000-0000-4000-8000-000000000002',
  name: 'Show 01.mkv',
  importedAtMs: 12,
  sourceKind: 'folder' as const,
  folderRootId: '00000000-0000-4000-8000-000000000001',
  folderPath: 'Season 1/Show 01.mkv',
  available: true,
};

test('library v1 accepts folder source rows without changing imported row compatibility', () => {
  const parsed = parseLibraryState({
    schemaVersion: 1,
    media: [
      {id: '00000000-0000-4000-8000-000000000003', relativePath: 'Imports/00000000-0000-4000-8000-000000000003/movie.mkv', name: 'movie.mkv', importedAtMs: 5},
      {...folderMedia, folderGrant: 'must-not-persist-here'},
    ],
    history: [],
  });
  expect(parsed.media).toHaveLength(2);
  expect(parsed.media[0]).toMatchObject({sourceKind: 'folder', relativePath: folderMedia.relativePath});
  expect(parsed.media[0]).not.toHaveProperty('folderGrant');
  expect(parsed.media[1]).toMatchObject({relativePath: 'Imports/00000000-0000-4000-8000-000000000003/movie.mkv'});
});

test('folder playback checkpoints use the shared history without losing unavailable media identity', () => {
  const withMedia = addImportedMedia(emptyLibraryState(), folderMedia);
  const saved = checkpointPlayback(withMedia, {
    mediaId: folderMedia.id,
    positionMs: 1500,
    durationMs: 5000,
    updatedAtMs: 100,
  });
  const unavailable = parseLibraryState({
    schemaVersion: 1,
    media: saved.media.map(row => row.id === folderMedia.id ? {...row, available: false} : row),
    history: saved.history,
  });
  expect(unavailable.media).toContainEqual(expect.objectContaining({id: folderMedia.id, available: false}));
  expect(unavailable.history).toContainEqual(expect.objectContaining({mediaId: folderMedia.id, positionMs: 1500}));
});

test('definitive EOF survives serialization without duration and old near-EOF history restarts conservatively', () => {
  const state = addImportedMedia(emptyLibraryState(), folderMedia);
  const ended = checkpointPlayback(state, {mediaId: folderMedia.id, positionMs: 0, durationMs: 0, updatedAtMs: 1, ended: true});
  expect(parseLibraryState(JSON.parse(JSON.stringify(ended))).history[0]).toMatchObject({completed: true, positionMs: 0, durationMs: 0});
  expect(isContinuingPlayback(ended.history[0])).toBe(false);
  expect(isContinuingPlayback({mediaId: folderMedia.id, positionMs: 1439999, durationMs: 1440000, updatedAtMs: 1})).toBe(false);
  expect(isContinuingPlayback({mediaId: folderMedia.id, positionMs: 1438000, durationMs: 1440000, updatedAtMs: 1})).toBe(true);
  const replay = checkpointPlayback(ended, {mediaId: folderMedia.id, positionMs: 30000, durationMs: 60000, updatedAtMs: 2});
  expect(replay.history[0].completed).toBeUndefined();
  expect(isContinuingPlayback(replay.history[0])).toBe(true);
});
