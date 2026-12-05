import AsyncStorage from '@react-native-async-storage/async-storage';

import {
  canReauthorizeFolderRoot,
  createStableFolderId,
  emptyFolderLibrary,
  findExistingFolderRoot,
  findManagedDownloadsRoot,
  folderMediaRelativeId,
  loadFolderLibrary,
  naturalCompare,
  parseFolderLibrary,
  reconcileFolderScan,
  scanFolderTree,
  saveFolderLibrary,
  validFolderRelativePath,
  type FolderEntryV1,
  type FolderRootV1,
} from './folderLibrary';

beforeEach(async () => AsyncStorage.clear());

const root: FolderRootV1 = {
  id: '00000000-0000-4000-8000-000000000001',
  name: 'Videos',
  grant: 'opaque-security-bookmark',
  identity: 'volume:root',
};

function rootEntry(id: string, path: string): FolderEntryV1 {
  return {
    id,
    rootId: root.id,
    path,
    directory: false,
    size: 12,
    modifiedAtMs: 34,
    available: true,
  };
}

test('folder index isolates corrupt rows and round-trips bookmarks and relative paths', async () => {
  const state = {
    schemaVersion: 1,
    roots: [root, {id: 'bad', name: '', grant: '/absolute/path'}],
    entries: [
      {
        id: '00000000-0000-4000-8000-000000000002',
        rootId: root.id,
        path: 'Season 1/Show 01.mkv',
        directory: false,
        identity: 'volume:file-1',
        size: 12,
        modifiedAtMs: 34,
        available: true,
      },
      {id: 'bad', rootId: 'unknown', path: '../escape.mp4'},
    ],
  } as unknown;
  const parsed = parseFolderLibrary(state);
  expect(parsed.roots).toEqual([root]);
  expect(parsed.entries).toHaveLength(1);
  await saveFolderLibrary(parsed);
  expect(await loadFolderLibrary()).toEqual(parsed);
  expect(await AsyncStorage.getItem('@orvex/folders/v1')).toContain('opaque-security-bookmark');
  expect(folderMediaRelativeId(root.id, parsed.entries[0].id)).toBe(
    `Folders/${root.id}/${parsed.entries[0].id}`,
  );
});

test('a damaged primary folder index restores from its valid key-level backup without overwriting it', async () => {
  const first = {schemaVersion: 1 as const, roots: [root], entries: []};
  const second = {...first, roots: [{...root, name: 'Updated Name'}]};
  await saveFolderLibrary(first);
  await saveFolderLibrary(second);
  expect(JSON.parse(await AsyncStorage.getItem('@orvex/folders/v1.backup') ?? '{}')).toEqual(first);
  await AsyncStorage.setItem('@orvex/folders/v1', '{truncated');

  const restored = await loadFolderLibrary();
  expect(restored).toEqual(first);
  const changed = {...restored, roots: [{...restored.roots[0], name: 'Recovered and Edited'}]};
  await saveFolderLibrary(changed);
  expect(JSON.parse(await AsyncStorage.getItem('@orvex/folders/v1') ?? '{}')).toEqual(changed);
  expect(JSON.parse(await AsyncStorage.getItem('@orvex/folders/v1.backup') ?? '{}')).toEqual(first);
});

test('unknown primary schema falls back to a valid backup and damaged backup is ignored', async () => {
  await AsyncStorage.setItem('@orvex/folders/v1', JSON.stringify({schemaVersion: 88, roots: [], entries: []}));
  await AsyncStorage.setItem('@orvex/folders/v1.backup', JSON.stringify({schemaVersion: 1, roots: [root], entries: []}));
  expect(await loadFolderLibrary()).toEqual({schemaVersion: 1, roots: [root], entries: []});
  await AsyncStorage.setItem('@orvex/folders/v1.backup', '{broken');
  expect(await loadFolderLibrary()).toEqual(emptyFolderLibrary());
});

test('a structurally incomplete primary falls back instead of becoming an empty valid index', async () => {
  const backup = {schemaVersion: 1, roots: [root], entries: []};
  await AsyncStorage.setItem('@orvex/folders/v1', JSON.stringify({schemaVersion: 1}));
  await AsyncStorage.setItem('@orvex/folders/v1.backup', JSON.stringify(backup));
  expect(await loadFolderLibrary()).toEqual(backup);
});

test('concurrent folder index saves serialize primary and backup snapshots in call order', async () => {
  const first = {schemaVersion: 1 as const, roots: [{...root, name: 'First'}], entries: []};
  const second = {schemaVersion: 1 as const, roots: [{...root, name: 'Second'}], entries: []};
  await Promise.all([saveFolderLibrary(first), saveFolderLibrary(second)]);
  expect(JSON.parse(await AsyncStorage.getItem('@orvex/folders/v1') ?? '{}')).toEqual(second);
  expect(JSON.parse(await AsyncStorage.getItem('@orvex/folders/v1.backup') ?? '{}')).toEqual(first);
});

test('folder paths reject traversal, backslashes and control characters', () => {
  expect(validFolderRelativePath('')).toBe(false);
  expect(validFolderRelativePath('', true)).toBe(true);
  expect(validFolderRelativePath('Season 1/Show 02.mkv')).toBe(true);
  expect(validFolderRelativePath('../outside.mp4')).toBe(false);
  expect(validFolderRelativePath('Season\\Show.mkv')).toBe(false);
  expect(validFolderRelativePath('Season\u0000Show.mkv')).toBe(false);
});

test('natural sorting compares numeric runs by value', () => {
  expect(['Episode 10.mkv', 'Episode 2.mkv', 'Episode 1.mkv'].sort(naturalCompare)).toEqual([
    'Episode 1.mkv',
    'Episode 2.mkv',
    'Episode 10.mkv',
  ]);
});

test('root deduplication prefers native identity and only falls back to exact bookmark grants', () => {
  const otherWithSameName = {...root, id: '00000000-0000-4000-8000-000000000010', identity: 'volume:other', grant: 'grant-other'};
  expect(findExistingFolderRoot([root, otherWithSameName], {identity: root.identity, grant: 'new-bookmark'})).toEqual(root);
  expect(findExistingFolderRoot([{...root, identity: undefined}], {grant: root.grant})).toEqual({...root, identity: undefined});
  expect(findExistingFolderRoot([root, otherWithSameName], {grant: 'unknown', identity: undefined})).toBeUndefined();
});

test('reauthorization only replaces a root after verifying native identity or exact bookmark equality', () => {
  expect(canReauthorizeFolderRoot(root, {grant: 'new', identity: root.identity})).toBe(true);
  expect(canReauthorizeFolderRoot(root, {grant: root.grant, identity: 'volume:other'})).toBe(false);
  expect(canReauthorizeFolderRoot(root, {grant: root.grant})).toBe(true);
  expect(canReauthorizeFolderRoot(root, {grant: 'other'})).toBe(false);
});

test('recursive scan lists directories and supported video files with progress and failure boundaries', async () => {
  const calls: string[] = [];
  const progress: number[] = [];
  const result = await scanFolderTree('handle', async (_handle, path) => {
    calls.push(path);
    if (path === '') return [
      {name: 'Season 1', directory: true, size: 0, modifiedAtMs: 1},
      {name: 'ignored.txt', directory: false, size: 1, modifiedAtMs: 1},
      {name: 'bad', directory: true, size: 0, modifiedAtMs: 1},
    ];
    if (path === 'bad') throw new Error('provider unavailable');
    if (path.endsWith('/nested')) return [];
    return [
      {name: 'Show E02.mkv', directory: false, identity: 'volume:2', size: 2, modifiedAtMs: 2},
      {name: 'nested', directory: true, size: 0, modifiedAtMs: 2},
    ];
  }, undefined, count => progress.push(count));
  expect(calls).toEqual(['', 'Season 1', 'bad', 'Season 1/nested']);
  expect(result.entries.map(row => row.path)).toEqual(['Season 1', 'bad', 'Season 1/Show E02.mkv', 'Season 1/nested']);
  expect(result.failedPaths).toContain('bad');
  expect(result.foldersScanned).toBe(4);
  expect(progress).toEqual([1, 2, 3, 4]);
  expect(result.cancelled).toBe(false);
});

test('recursive scan honors cancellation without declaring unseen rows deleted', async () => {
  let cancelled = false;
  const result = await scanFolderTree('handle', async () => [
    {name: 'Season 1', directory: true, size: 0, modifiedAtMs: 1},
  ], () => cancelled, count => { if (count === 1) cancelled = true; });
  expect(result.cancelled).toBe(true);
  expect(result.entries).toHaveLength(1);
  expect(result.failedPaths).toEqual([]);
});

test('partial reconciliation preserves unseen old rows as available', () => {
  const old = [rootEntry('00000000-0000-4000-8000-000000000051', 'Unvisited/Old.mkv')];
  const partial = reconcileFolderScan(
    root.id,
    old,
    [{path: 'Seen/New.mkv', raw: {name: 'New.mkv', directory: false, size: 6, modifiedAtMs: 7}}],
    [],
    () => '00000000-0000-4000-8000-000000000052',
    true,
  );
  expect(partial.find(entry => entry.id === old[0].id)?.available).toBe(true);
  expect(partial.some(entry => entry.path === 'Seen/New.mkv' && entry.available)).toBe(true);
});

test('reconciliation preserves IDs on a unique file identity and retains entries below failed folders', () => {
  const existing: FolderEntryV1[] = [
    {
      id: '00000000-0000-4000-8000-000000000002',
      rootId: root.id,
      path: 'Season 1/Show 01.mkv',
      directory: false,
      identity: 'volume:file-1',
      size: 12,
      modifiedAtMs: 34,
      available: true,
    },
    {
      id: '00000000-0000-4000-8000-000000000003',
      rootId: root.id,
      path: 'Season 1/Unreadable/Show 02.mkv',
      directory: false,
      identity: 'volume:file-2',
      size: 56,
      modifiedAtMs: 78,
      available: true,
    },
  ];
  const result = reconcileFolderScan(
    root.id,
    existing,
    [{path: 'Renamed/Show 01.mkv', raw: {
      name: 'Show 01.mkv', directory: false, identity: 'volume:file-1', size: 13, modifiedAtMs: 35,
    }}],
    ['Season 1/Unreadable'],
    () => '00000000-0000-4000-8000-000000000099',
  );
  expect(result.find(entry => entry.identity === 'volume:file-1')).toMatchObject({
    id: existing[0].id,
    path: 'Renamed/Show 01.mkv',
    available: true,
  });
  expect(result.find(entry => entry.identity === 'volume:file-2')).toMatchObject({
    id: existing[1].id,
    available: true,
  });
});

test('a complete readable scan removes entries no longer present in the folder', () => {
  const previous = [rootEntry('00000000-0000-4000-8000-000000000041', 'Removed.mkv')];
  expect(reconcileFolderScan(root.id, previous, [])).toEqual([]);
});

test('reconciliation never merges same-titled copies without an identity', () => {
  const result = reconcileFolderScan(
    root.id,
    [],
    [
      {path: 'A/Show.mkv', raw: {name: 'Show.mkv', directory: false, size: 10, modifiedAtMs: 20}},
      {path: 'B/Show.mkv', raw: {name: 'Show.mkv', directory: false, size: 10, modifiedAtMs: 20}},
    ],
    [],
    (() => {
      const ids = ['00000000-0000-4000-8000-000000000011', '00000000-0000-4000-8000-000000000012'];
      return () => ids.shift() ?? createStableFolderId(() => 0.1);
    })(),
  );
  expect(result.map(entry => entry.path)).toEqual(['A/Show.mkv', 'B/Show.mkv']);
  expect(new Set(result.map(entry => entry.id)).size).toBe(2);
});

test('reconciliation does not reuse identity-bearing entries when identity is ambiguous', () => {
  const existing = [
    {...rootEntry('00000000-0000-4000-8000-000000000021', 'A/Show.mkv'), identity: 'volume:shared'},
    {...rootEntry('00000000-0000-4000-8000-000000000022', 'B/Show.mkv'), identity: 'volume:shared'},
  ];
  const result = reconcileFolderScan(root.id, existing, existing.map(entry => ({
    path: entry.path,
    raw: {name: entry.path.split('/').pop()!, directory: false, identity: entry.identity, size: entry.size, modifiedAtMs: entry.modifiedAtMs},
  })));
  expect(result.filter(entry => entry.available).map(entry => entry.id)).not.toEqual(existing.map(entry => entry.id));
  expect(result.some(entry => existing.some(old => old.id === entry.id))).toBe(false);
});

test('a missing native identity cannot make an identity-bearing path reuse the old playback ID', () => {
  const existing = {...rootEntry('00000000-0000-4000-8000-000000000031', 'Show.mkv'), identity: 'volume:old'};
  const result = reconcileFolderScan(root.id, [existing], [{
    path: existing.path,
    raw: {name: 'Show.mkv', directory: false, size: existing.size, modifiedAtMs: existing.modifiedAtMs},
  }], [], () => '00000000-0000-4000-8000-000000000032');
  expect(result.map(entry => entry.id)).toEqual(['00000000-0000-4000-8000-000000000032']);
});

test('a new or ambiguous native identity cannot path-match an identity-less old row', () => {
  const existing = rootEntry('00000000-0000-4000-8000-000000000061', 'Season/Show.mkv');
  const result = reconcileFolderScan(root.id, [existing], [{
    path: existing.path,
    raw: {name: 'Show.mkv', directory: false, identity: 'volume:new-file', size: existing.size, modifiedAtMs: existing.modifiedAtMs},
  }], [], () => '00000000-0000-4000-8000-000000000062');
  expect(result.map(entry => entry.id)).toEqual(['00000000-0000-4000-8000-000000000062']);
});

test('unknown folder index schema resets without touching the imported library key', async () => {
  await AsyncStorage.setItem('@orvex/library/v1', 'keep-imported-library');
  await AsyncStorage.setItem('@orvex/folders/v1', JSON.stringify({schemaVersion: 99, roots: [], entries: []}));
  expect(await loadFolderLibrary()).toEqual(emptyFolderLibrary());
  expect(await AsyncStorage.getItem('@orvex/library/v1')).toBe('keep-imported-library');
});

test('managed downloads root matching never falls back to display name', () => {
  const externalSameName: FolderRootV1 = {
    id: '00000000-0000-4000-8000-000000000091',
    name: 'Orvex 下载',
    grant: 'external-grant',
    identity: 'location:external-downloads',
  };
  const externalNamelessIdentity: FolderRootV1 = {
    id: '00000000-0000-4000-8000-000000000092',
    name: 'Orvex 下载',
    grant: 'external-legacy-grant',
  };
  const managedRoot: FolderRootV1 = {
    id: '00000000-0000-4000-8000-000000000093',
    name: 'Orvex 下载',
    grant: 'old-managed-grant',
    identity: 'location:app-container:documents/OrvexDownloads',
  };

  expect(
    findManagedDownloadsRoot([externalSameName, externalNamelessIdentity], {
      grant: 'new-managed-grant',
      managedGrant: 'initial-managed-grant',
      identity: 'location:app-container:documents/OrvexDownloads',
    }),
  ).toBeUndefined();

  expect(
    findManagedDownloadsRoot([externalSameName, managedRoot], {
      grant: 'refreshed-managed-grant',
      managedGrant: 'initial-managed-grant',
      identity: 'location:app-container:documents/OrvexDownloads',
    }),
  ).toEqual(managedRoot);

  expect(
    findManagedDownloadsRoot([externalSameName, externalNamelessIdentity], {
      grant: 'refreshed-managed-grant',
      managedGrant: 'external-legacy-grant',
      identity: 'location:app-container:documents/OrvexDownloads',
    }),
  ).toEqual(externalNamelessIdentity);
});

test('saveFolderLibrary refuses to overwrite an unsupported future schema', async () => {
  const futurePayload = JSON.stringify({schemaVersion: 2, roots: [root], entries: []});
  await AsyncStorage.setItem('@orvex/folders/v1', futurePayload);
  await expect(saveFolderLibrary(emptyFolderLibrary())).rejects.toThrow('unsupported schema');
  expect(await AsyncStorage.getItem('@orvex/folders/v1')).toBe(futurePayload);
});

test('reconcileFolderScan does not reuse location-based identity when size or mtime changed', () => {
  const existing = {
    ...rootEntry('00000000-0000-4000-8000-000000000081', 'Show.mkv'),
    identity: 'location:app:Show.mkv',
    size: 1024,
    modifiedAtMs: 1000,
  };
  const result = reconcileFolderScan(
    root.id,
    [existing],
    [{path: 'Show.mkv', raw: {name: 'Show.mkv', directory: false, identity: 'location:app:Show.mkv', size: 2048, modifiedAtMs: 2000}}],
    [],
    () => '00000000-0000-4000-8000-000000000082',
  );
  expect(result.map(entry => entry.id)).toEqual(['00000000-0000-4000-8000-000000000082']);
});
