import AsyncStorage from '@react-native-async-storage/async-storage';
import {loadFileReferenceGrants, resetFileReferenceGrants, saveFileReferenceGrant} from '../src/media/fileReferenceStore';
import {loadCatalogRecords, resetCatalogRecords} from '../src/media/catalogReset';
const key = '@orvex/file-reference-grants/v1';
const first = '00000000-0000-4000-8000-000000000001';
const second = '00000000-0000-4000-8000-000000000002';
const value = {grant: 'synthetic-grant', canonicalIdentity: 'v1:document:synthetic-volume:7'};
beforeEach(async () => {jest.restoreAllMocks(); await AsyncStorage.clear();});

test('serialized grants preserve concurrent updates and snapshot caller values', async () => {
  const mutable = {...value};
  const a = saveFileReferenceGrant(first, mutable);
  mutable.grant = 'changed-after-call';
  const b = saveFileReferenceGrant(second, {grant: 'second-grant'});
  await Promise.all([a, b]);
  expect(await loadFileReferenceGrants()).toEqual({[first]: value, [second]: {grant: 'second-grant'}});
  const [catalog] = await loadCatalogRecords();
  expect(catalog.media).toEqual([]); // Unpublished grants do not resurrect media.
});
test('malformed existing storage fails closed and is not replaced by a save', async () => {
  await AsyncStorage.setItem(key, '{broken');
  await expect(loadFileReferenceGrants()).rejects.toThrow('unreadable');
  await expect(saveFileReferenceGrant(first, value)).rejects.toThrow('unreadable');
  expect(await AsyncStorage.getItem(key)).toBe('{broken');
});
test('invalid identity/source rows are rejected without changing storage', async () => {
  await expect(saveFileReferenceGrant('__proto__', value)).rejects.toThrow('source ID');
  await expect(saveFileReferenceGrant(first, {...value, canonicalIdentity: 'temporary-or-path'})).rejects.toThrow('authorization');
  expect(await AsyncStorage.getItem(key)).toBeNull();
});
test('failed write does not report success and later retry is allowed', async () => {
  const actual = jest.mocked(AsyncStorage.setItem).getMockImplementation()!;
  jest.spyOn(AsyncStorage, 'setItem').mockImplementationOnce(async () => {throw new Error('disk unavailable');});
  await expect(saveFileReferenceGrant(first, value)).rejects.toThrow('disk unavailable');
  jest.mocked(AsyncStorage.setItem).mockImplementation(actual);
  await saveFileReferenceGrant(first, value);
  expect(await loadFileReferenceGrants()).toEqual({[first]: value});
});
test('reset drains prior writes and removes only private grants', async () => {
  await AsyncStorage.setItem('@orvex/settings/example', 'unchanged');
  const pending = saveFileReferenceGrant(first, value);
  const reset = resetFileReferenceGrants();
  await Promise.all([pending, reset]);
  expect(await AsyncStorage.getItem(key)).toBeNull();
  expect(await loadFileReferenceGrants()).toEqual({});
  expect(await AsyncStorage.getItem('@orvex/settings/example')).toBe('unchanged');
});
test('confirmed catalog reset removes grants; failed removal retains intent for startup retry', async () => {
  await saveFileReferenceGrant(first, value);
  const actual = jest.mocked(AsyncStorage.removeItem).getMockImplementation()!;
  let fail = true;
  jest.spyOn(AsyncStorage, 'removeItem').mockImplementation(async target => {
    if (target === key && fail) {fail = false; throw new Error('locked');}
    return actual(target);
  });
  await expect(resetCatalogRecords()).rejects.toThrow('locked');
  expect(await AsyncStorage.getItem('@orvex/catalog-reset/pending-v1')).toBe('confirmed');
  await loadCatalogRecords();
  expect(await AsyncStorage.getItem(key)).toBeNull();
  expect(await AsyncStorage.getItem('@orvex/catalog-reset/pending-v1')).toBeNull();
  jest.mocked(AsyncStorage.removeItem).mockImplementation(actual);
});
