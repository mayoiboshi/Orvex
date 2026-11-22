import {createHomeModulePreferencesStore, parseHomeModulePreferences, HOME_MODULES_KEY} from './homeModulePreferences';
import {defaultHomeModules} from './homeModules';
const storage = () => ({getItem: jest.fn<Promise<string | null>, [string]>().mockResolvedValue(null), setItem: jest.fn<Promise<void>, [string, string]>().mockResolvedValue(undefined)});
test('defaults and corrupt/future schemas recover without guessing', () => {
  expect(parseHomeModulePreferences(null)).toEqual(defaultHomeModules());
  expect(parseHomeModulePreferences({schemaVersion: 2, modules: []})).toEqual(defaultHomeModules());
});
test('defensive records preserve valid order/hide, dedupe, restore missing builtins, strip extra data', () => {
  const modules = parseHomeModulePreferences({schemaVersion: 1, modules: [
    {id: 'rated', kind: 'rated', name: 'override', visible: false, mediaIds: ['secret']},
    {id: 'rated', kind: 'rated', visible: true},
    {id: 'custom-a', kind: 'smart', name: '  分类 ', visible: true, filters: {source: 'file', type: 'unknown', watched: 'unwatched'}, paths: ['/secret']},
    {id: 'custom-b', kind: 'smart', name: 'bad', visible: true, filters: {source: 'server', type: 'all', watched: 'all'}},
  ]});
  expect(modules.map(row => row.id)).toEqual(['rated', 'custom-a', 'added', 'watched', 'unwatched']);
  expect(modules[0].name).toBe('最受好评'); expect(modules[0].visible).toBe(false);
  expect(JSON.stringify(modules)).not.toContain('secret'); expect(modules[1].name).toBe('分类');
});
test('cannot save before successful read; read error cannot overwrite disk', async () => {
  const disk = storage(); const store = createHomeModulePreferencesStore(disk);
  await expect(store.save(defaultHomeModules())).rejects.toThrow();
  disk.getItem.mockRejectedValueOnce(new Error('read failure'));
  await expect(store.load()).rejects.toThrow();
  await expect(store.save(defaultHomeModules())).rejects.toThrow();
  expect(disk.setItem).not.toHaveBeenCalled();
});
test('parse failure recovers in memory without automatic write, then valid layout roundtrips', async () => {
  const disk = storage(); disk.getItem.mockResolvedValueOnce('{bad'); const store = createHomeModulePreferencesStore(disk);
  expect(await store.load()).toEqual(defaultHomeModules()); expect(disk.setItem).not.toHaveBeenCalled();
  const modules = defaultHomeModules().reverse(); modules[0].visible = false;
  await store.save(modules);
  const value = disk.setItem.mock.calls[0][1]; disk.getItem.mockResolvedValue(value);
  expect(await store.load()).toEqual(modules); expect(disk.setItem.mock.calls[0][0]).toBe(HOME_MODULES_KEY);
});
test('write failure is surfaced and retry preserves operation ordering and immutable snapshot', async () => {
  const disk = storage(); const store = createHomeModulePreferencesStore(disk); await store.load();
  disk.setItem.mockRejectedValueOnce(new Error('full'));
  const first = defaultHomeModules(); const next = defaultHomeModules().reverse();
  const a = store.save(first); const b = store.save(next); next[0].visible = false;
  await expect(a).rejects.toThrow('full'); await b;
  expect(JSON.parse(disk.setItem.mock.calls[1][1]).modules[0].visible).toBe(true);
  await store.save(next); expect(disk.setItem).toHaveBeenCalledTimes(3);
});
