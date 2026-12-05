import {checkpointPlayback, emptyLibraryState, parseLibraryState} from './libraryState';
import {canonicalCandidates, ingestReference, pruneRemovedFolderEntries, reconcileFolderMedia, removeReferenceSource, resolveFolderMediaId} from './referenceCatalog';
const id = (n: number) => `00000000-0000-4000-8000-${String(n).padStart(12, '0')}`;
const identity = 'v1:document:volume-A:42';
const reference = {sourceId: id(3), proposedMediaId: id(1), name: 'episode.mkv', importedAtMs: 1, canonicalIdentity: identity};
const folder = {rootId: id(4), entryId: id(2), path: 'episode.mkv', name: 'episode.mkv', importedAtMs: 2, available: true, canonicalIdentity: identity};

test.each(['reference-first', 'folder-first'])('%s retains canonical ID/history after verified reverse observation', order => {
  const first = order === 'reference-first' ? ingestReference(emptyLibraryState(), reference) : reconcileFolderMedia(emptyLibraryState(), folder);
  const saved = checkpointPlayback(first.state, {mediaId: first.mediaId, positionMs: 42000, durationMs: 100000, updatedAtMs: 5});
  const second = order === 'reference-first' ? reconcileFolderMedia(saved, {...folder, verifiedMatchMediaId: first.mediaId}) : ingestReference(saved, {...reference, verifiedMatchMediaId: first.mediaId});
  expect(second.mediaId).toBe(first.mediaId); expect(second.state.media).toHaveLength(1);
  expect(second.state.history[0].positionMs).toBe(42000); expect(second.state.catalogSources).toHaveLength(2);
  expect(resolveFolderMediaId(second.state, folder.rootId, folder.entryId)).toBe(first.mediaId);
  const cold = parseLibraryState(JSON.parse(JSON.stringify(second.state)));
  expect(cold).toEqual(second.state); expect(canonicalCandidates(cold, identity)).toEqual([first.mediaId]);
  expect(checkpointPlayback(cold, {mediaId: first.mediaId, positionMs: 43000, durationMs: 100000, updatedAtMs: 6}).catalogSources).toEqual(cold.catalogSources);
});

test('persisted identity alone never authorizes merge', () => {
  const first = ingestReference(emptyLibraryState(), reference);
  const second = reconcileFolderMedia(first.state, folder);
  expect(second.state.media).toHaveLength(2);
  expect(canonicalCandidates(second.state, identity)).toHaveLength(2);
  const third = ingestReference(second.state, {...reference, sourceId: id(5), proposedMediaId: id(6), verifiedMatchMediaId: first.mediaId});
  expect(third.state.media).toHaveLength(3);
});

test.each([undefined, 'volume-A:42', 'v1:document:volume-B:42'])('unknown/different identity %s never merges despite requested target', canonicalIdentity => {
  const first = ingestReference(emptyLibraryState(), reference);
  expect(reconcileFolderMedia(first.state, {...folder, canonicalIdentity, verifiedMatchMediaId: first.mediaId}).state.media).toHaveLength(2);
});

test('same locator reuses canonical without creating another row; changed identity fails closed', () => {
  const first = reconcileFolderMedia(emptyLibraryState(), folder);
  expect(reconcileFolderMedia(first.state, {...folder, path: 'renamed.mkv'}).state.media).toHaveLength(1);
  expect(() => reconcileFolderMedia(first.state, {...folder, canonicalIdentity: 'v1:document:volume-A:99'})).toThrow('Source identity changed');
});

test('legacy copies never enter identity candidates and remain untouched', () => {
  const legacy = parseLibraryState({schemaVersion: 1, media: [{id: id(9), relativePath: `Imports/${id(9)}/episode.mkv`, name: 'episode.mkv', importedAtMs: 0}], history: [],
    catalogSources: [{kind: 'reference', sourceId: id(8), mediaId: id(9), canonicalIdentity: identity}]});
  expect(canonicalCandidates(legacy, identity)).toEqual([]);
  expect(ingestReference(legacy, {...reference, verifiedMatchMediaId: id(9)}).state.media).toHaveLength(2);
});

test('grant and native handoff fields never survive catalog parsing', () => {
  const first = ingestReference(emptyLibraryState(), reference);
  const parsed = parseLibraryState({...first.state, media: [{...first.state.media[0], fileGrant: 'secret', fileIdentity: identity}]});
  expect(JSON.stringify(parsed)).not.toContain('secret'); expect(parsed.media[0].fileIdentity).toBeUndefined();
});

test('missing identity on repeated source does not downgrade expected identity', () => {
  const first = reconcileFolderMedia(emptyLibraryState(), folder);
  const repeated = reconcileFolderMedia(first.state, {...folder, canonicalIdentity: undefined});
  expect(repeated.state.catalogSources?.[0].canonicalIdentity).toBe(identity);
  expect(() => reconcileFolderMedia(repeated.state, {...folder, canonicalIdentity: 'v1:document:volume-A:99'})).toThrow('Source identity changed');
  const file = ingestReference(emptyLibraryState(), reference);
  const fileRepeated = ingestReference(file.state, {...reference, canonicalIdentity: undefined});
  expect(fileRepeated.state.catalogSources?.[0].canonicalIdentity).toBe(identity);
});

test('reconciling an existing entry preserves equal-date list ordering', () => {
  const first = reconcileFolderMedia(emptyLibraryState(), folder);
  const second = ingestReference(first.state, {...reference, importedAtMs: folder.importedAtMs, canonicalIdentity: undefined});
  const order = second.state.media.map(row => row.id);
  const repeated = reconcileFolderMedia(second.state, {...folder, path: 'renamed.mkv'});
  expect(repeated.state.media.map(row => row.id)).toEqual(order);
});

test('pruneRemovedFolderEntries removes deleted folder media unless backed by another source', () => {
  const added = reconcileFolderMedia(emptyLibraryState(), folder);
  const pruned = pruneRemovedFolderEntries(added.state, folder.rootId, new Set());
  expect(pruned.media).toEqual([]);
  expect(pruned.catalogSources).toBeUndefined();

  const sharedRef = ingestReference(added.state, {...reference, canonicalIdentity: undefined});
  const withTwoSources = reconcileFolderMedia(sharedRef.state, {...folder, entryId: '00000000-0000-4000-8000-000000000009', path: 'other.mkv'});
  const prunedShared = pruneRemovedFolderEntries(withTwoSources.state, folder.rootId, new Set());
  expect(prunedShared.media.map(row => row.id)).toEqual([sharedRef.mediaId]);
});

test('removeReferenceSource removes dead single-file reference unless another source backs it', () => {
  const added = ingestReference(emptyLibraryState(), reference);
  const removed = removeReferenceSource(added.state, added.mediaId, reference.sourceId);
  expect(removed.media).toEqual([]);
  expect(removed.catalogSources).toBeUndefined();

  const mergedFolder = reconcileFolderMedia(added.state, {
    ...folder,
    canonicalIdentity: identity,
    verifiedMatchMediaId: added.mediaId,
  });
  const afterRefRemoved = removeReferenceSource(mergedFolder.state, added.mediaId, reference.sourceId);
  expect(afterRefRemoved.media).toHaveLength(1);
  expect(afterRefRemoved.media[0]).toMatchObject({
    id: added.mediaId,
    sourceKind: 'folder',
    folderRootId: folder.rootId,
    folderEntryId: folder.entryId,
  });
  expect(afterRefRemoved.media[0].referenceSourceId).toBeUndefined();

  const folderFirst = reconcileFolderMedia(emptyLibraryState(), folder);
  const refMerged = ingestReference(folderFirst.state, {
    ...reference,
    canonicalIdentity: identity,
    verifiedMatchMediaId: folderFirst.mediaId,
  });
  const afterFolderPruned = pruneRemovedFolderEntries(refMerged.state, folder.rootId, new Set());
  expect(afterFolderPruned.media).toHaveLength(1);
  expect(afterFolderPruned.media[0]).toMatchObject({
    id: folderFirst.mediaId,
    sourceKind: 'reference',
    referenceSourceId: reference.sourceId,
    relativePath: `References/${folderFirst.mediaId}`,
  });
  expect(afterFolderPruned.media[0].folderEntryId).toBeUndefined();
});

test('reconcileFolderMediaBatch produces the same state and IDs as sequential reconcileFolderMedia', () => {
  const {reconcileFolderMediaBatch} = require('./referenceCatalog') as typeof import('./referenceCatalog');
  const second = {
    ...folder,
    entryId: '00000000-0000-4000-8000-000000000008',
    path: 'Season 1/02.mkv',
    name: '02.mkv',
    importedAtMs: 1234,
  };
  const inputs = [folder, second];
  let sequential = emptyLibraryState();
  for (const item of inputs) {
    sequential = reconcileFolderMedia(sequential, item).state;
  }
  const batched = reconcileFolderMediaBatch(emptyLibraryState(), inputs);
  expect(batched.state).toEqual(sequential);
  expect(batched.mediaIds.get(folder.entryId)).toBe(folder.entryId);
  expect(batched.mediaIds.get(second.entryId)).toBe(second.entryId);
});

test('reconcileFolderMedia updates display name and relativePath on rename and prunes orphaned history', () => {
  const initial = reconcileFolderMedia(emptyLibraryState(), {
    ...folder,
    canonicalIdentity: identity,
  });
  const withHistory = {
    ...initial.state,
    history: [{mediaId: initial.mediaId, positionMs: 12000, durationMs: 60000, updatedAtMs: 500}],
  };
  const renamed = reconcileFolderMedia(withHistory, {
    ...folder,
    path: 'Season 1/Correct E02.mkv',
    name: 'Correct E02.mkv',
    canonicalIdentity: identity,
  });
  expect(renamed.mediaId).toBe(initial.mediaId);
  expect(renamed.state.media[0].name).toBe('Correct E02.mkv');
  expect(renamed.state.media[0].folderPath).toBe('Season 1/Correct E02.mkv');
  const pruned = pruneRemovedFolderEntries(renamed.state, folder.rootId, new Set());
  expect(pruned.media).toEqual([]);
  expect(pruned.history).toEqual([]);
});
