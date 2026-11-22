import AsyncStorage from '@react-native-async-storage/async-storage';
import {folderAccess} from '../src/media/folderAccess';
import {SubtitleDirectoryController, type SubtitleDirectoryContext} from '../src/subtitles/subtitleDirectoryController';
jest.mock('../src/media/folderAccess', () => ({folderAccess: {acquire: jest.fn(), list: jest.fn(), release: jest.fn()}}));
const options = {smartEnabled: true, explicitIntent: 'none' as const};
const root = {id: '00000000-0000-4000-8000-000000000001', name: 'SD', grant: 'private-bookmark'};
const media = {id: 'video', name: 'Detective Conan 0615.mkv', relativePath: 'unused', importedAtMs: 0, folderRootId: root.id, folderGrant: root.grant, folderPath: 'Conan/Detective Conan 0615.mkv'};
let context: SubtitleDirectoryContext;
let controller: SubtitleDirectoryController;
const entries = () => [
  {name: media.name, directory: false, size: 1, modifiedAtMs: 1},
  {name: '615集 日记奏出的秘密.ass', directory: false, size: 1, modifiedAtMs: 1},
];
const deferred = <T,>() => {let resolve!: (value: T) => void; const promise = new Promise<T>(done => {resolve = done;}); return {resolve, promise};};
beforeEach(() => {
  jest.restoreAllMocks(); jest.clearAllMocks();
  context = {sessionId: 'session', generation: '1', visible: true, media: {...media}, root: {...root}};
  controller = new SubtitleDirectoryController(() => context);
  jest.mocked(folderAccess.acquire).mockResolvedValue({handle: 'lease'});
  jest.mocked(folderAccess.list).mockImplementation(async () => entries());
  jest.mocked(folderAccess.release).mockResolvedValue(undefined);
});
test('unique Conan0615→615 auto with no work, trust, root or file canonical ID; no trust storage access', async () => {
  const read = jest.spyOn(AsyncStorage, 'getItem'); const write = jest.spyOn(AsyncStorage, 'setItem');
  const result = await controller.scan('first', options);
  expect(result?.automaticId).toBe(entries()[1].name);
  expect(result?.items[0]).toMatchObject({recommended: true, autoEligible: true});
  expect(result).not.toHaveProperty('trust'); expect(read).not.toHaveBeenCalled(); expect(write).not.toHaveBeenCalled();
  expect(folderAccess.list).toHaveBeenCalledWith('lease', 'Conan'); expect(folderAccess.release).toHaveBeenCalledWith('lease');
  expect(JSON.stringify(result)).not.toContain(root.grant);
});
test('smart OFF and later manual/Off intent suppress auto without hiding recommendations', async () => {
  for (const opts of [{...options, smartEnabled: false}, {...options, explicitIntent: 'manual' as const}, {...options, explicitIntent: 'off' as const}]) {
    const result = await controller.scan('guard', opts);
    expect(result?.automaticId).toBeUndefined(); expect(result?.items[0].recommended).toBe(true);
  }
});
test('duplicate episode candidates block regardless exact/name ranking and duplicate list identities block', async () => {
  const exact = {...entries()[1], name: 'Detective Conan 0615.ass'};
  for (const listing of [[...entries(), exact], [...entries(), entries()[1]]]) {
    jest.mocked(folderAccess.list).mockResolvedValueOnce(listing);
    expect((await controller.scan('tie', options))?.automaticId).toBeUndefined();
  }
});
test('partial/error and truncated scans never expose an automatic candidate', async () => {
  jest.mocked(folderAccess.list).mockResolvedValueOnce([...entries(), {...entries()[1], name: 'broken.ass', error: 'unreadable'}]);
  expect(await controller.scan('partial', options)).toMatchObject({error: expect.stringContaining('部分目录'), automaticId: undefined});
  const many = Array.from({length: 1000}, (_, i) => ({...entries()[1], name: `unrelated${i}.ass`}));
  jest.mocked(folderAccess.list).mockResolvedValueOnce([...entries(), ...many]);
  const result = await controller.scan('truncated', options);
  expect(result?.items).toHaveLength(1000); expect(result?.automaticId).toBeUndefined(); expect(result?.error).toContain('前 1000');
});
test('stale scan, hidden player, changed source/grant/generation/session and invalidate never publish', async () => {
  for (const mutate of [() => {context.visible = false;}, () => {context.generation = '2';}, () => {context.sessionId = 'next';},
    () => {context.media = {...media, id: 'next'};}, () => {context.root = {...root, grant: 'revoked'};}, () => {controller.invalidate();}]) {
    context = {sessionId: 'session', generation: '1', visible: true, media: {...media}, root: {...root}};
    const pending = deferred<Awaited<ReturnType<typeof folderAccess.list>>>();
    jest.mocked(folderAccess.list).mockReturnValueOnce(pending.promise);
    const scan = controller.scan('old', options); await Promise.resolve();
    mutate(); pending.resolve(entries()); expect(await scan).toBeNull();
  }
  expect(folderAccess.release).toHaveBeenCalledTimes(6);
});
test('newer scan wins; change during async lease release also invalidates completed result', async () => {
  const pending = deferred<Awaited<ReturnType<typeof folderAccess.list>>>();
  jest.mocked(folderAccess.list).mockReturnValueOnce(pending.promise);
  const old = controller.scan('old', options); await Promise.resolve();
  expect((await controller.scan('new', options))?.token).toBe('new'); pending.resolve(entries()); expect(await old).toBeNull();
  const release = deferred<void>(); jest.mocked(folderAccess.release).mockReturnValueOnce(release.promise);
  const finishing = controller.scan('finishing', options); for (let i = 0; i < 5; i++) await Promise.resolve();
  controller.invalidate(); release.resolve(); expect(await finishing).toBeNull();
});
test('expired/missing/mismatched authorization, invalid parent and changed known video identity fail closed', async () => {
  jest.mocked(folderAccess.acquire).mockRejectedValueOnce(new Error('expired'));
  expect(await controller.scan('expired', options)).toMatchObject({error: expect.stringContaining('授权已失效')});
  context.root = undefined; expect(await controller.scan('removed', options)).toMatchObject({error: expect.stringContaining('授权已变化')});
  context.root = {...root, grant: 'other'}; expect(await controller.scan('changed', options)).toMatchObject({error: expect.stringContaining('授权已变化')});
  context.root = root; context.media = {...media, folderPath: '../615.mkv'};
  expect(await controller.scan('parent', options)).toMatchObject({error: expect.stringContaining('没有所在文件夹权限')});
  context.media = {...media, fileIdentity: 'v1:document:known:2'};
  expect(await controller.scan('identity', options)).toMatchObject({error: expect.stringContaining('身份已变化')});
});

test('known conflicting reacquired root identity vetoes, but absent identity never gates matching', async () => {
  context.root = {...root, identity: 'known-root'};
  jest.mocked(folderAccess.acquire).mockResolvedValueOnce({handle: 'lease', identity: 'other-root'});
  expect(await controller.scan('conflict', options)).toMatchObject({error: expect.stringContaining('目录身份已变化')});
  expect(folderAccess.list).not.toHaveBeenCalled(); expect(folderAccess.release).toHaveBeenCalledWith('lease');
  expect((await controller.scan('missing-identity', options))?.automaticId).toBe(entries()[1].name);
});

test('invalidate returns true while scanning and resets active to false when scan completes or rejects', async () => {
  const pending = deferred<Awaited<ReturnType<typeof folderAccess.list>>>();
  jest.mocked(folderAccess.list).mockReturnValueOnce(pending.promise);
  const inFlight = controller.scan('in-flight', options);
  await Promise.resolve();
  expect(controller.invalidate()).toBe(true);
  expect(controller.invalidate()).toBe(false);
  pending.resolve(entries());
  await inFlight;

  await controller.scan('done', options);
  expect(controller.invalidate()).toBe(false);

  context.root = undefined;
  await controller.scan('early-error', options);
  expect(controller.invalidate()).toBe(false);
});
