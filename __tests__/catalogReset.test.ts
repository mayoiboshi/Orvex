import AsyncStorage from '@react-native-async-storage/async-storage';
import {loadCatalogRecords, resetCatalogRecords} from '../src/media/catalogReset';
import {emptyFolderLibrary, saveFolderLibrary} from '../src/media/folderLibrary';
import {emptyLibraryState} from '../src/media/libraryState';
const libraryKey='@orvex/library/v1', folderKey='@orvex/folders/v1', backupKey='@orvex/folders/v1.backup', marker='@orvex/catalog-reset/pending-v1';
beforeEach(async()=>{await AsyncStorage.clear();jest.restoreAllMocks();});
test('confirmed reset empties only canonical records, removes old recovery copy, preserves settings and metadata',async()=>{
  const source={schemaVersion:1 as const,roots:[{id:'00000000-0000-4000-8000-000000000001',name:'Source',grant:'opaque'}],entries:[]};
  await AsyncStorage.setItem(folderKey,JSON.stringify(source));await AsyncStorage.setItem(backupKey,JSON.stringify(source));
  await AsyncStorage.setItem(libraryKey,JSON.stringify({schemaVersion:1,media:[],history:[]}));
  await AsyncStorage.setItem('@orvex/metadata/anime/v1','private metadata unchanged');
  await AsyncStorage.setItem('@orvex/settings/player-controls/v1','settings unchanged');
  await AsyncStorage.setItem('@orvex/subtitle-directory-trust/v1', 'directory confirmations');
  await AsyncStorage.setItem('@orvex/subtitle-directory-trust/pending-v1', 'unfinished confirmation');
  const queued=saveFolderLibrary(source); const reset=resetCatalogRecords();await Promise.all([queued,reset]);
  expect(await AsyncStorage.getItem(folderKey)).toBe(JSON.stringify(emptyFolderLibrary()));
  expect(await AsyncStorage.getItem(libraryKey)).toBe(JSON.stringify(emptyLibraryState()));
  expect(await AsyncStorage.getItem(backupKey)).toBeNull();expect(await AsyncStorage.getItem(marker)).toBeNull();
  expect(await AsyncStorage.getItem('@orvex/metadata/anime/v1')).toBe('private metadata unchanged');
  expect(await AsyncStorage.getItem('@orvex/settings/player-controls/v1')).toBe('settings unchanged');
  expect(await AsyncStorage.getItem('@orvex/subtitle-directory-trust/v1')).toBeNull();
  expect(await AsyncStorage.getItem('@orvex/subtitle-directory-trust/pending-v1')).toBeNull();
});
test('partial failure leaves intent, next load retries before exposing old folder recovery',async()=>{
  await AsyncStorage.setItem(backupKey,'old source copy');
  const actual=jest.mocked(AsyncStorage.setItem).getMockImplementation()!;
  let failed=false;
  jest.spyOn(AsyncStorage,'setItem').mockImplementation(async(key,value)=>{
    if(key===libraryKey&&!failed){failed=true;throw new Error('disk unavailable');}
    return actual(key,value);
  });
  await expect(resetCatalogRecords()).rejects.toThrow('disk unavailable');
  expect(await AsyncStorage.getItem(marker)).toBe('confirmed');
  const [library,folders]=await loadCatalogRecords();
  expect(library).toEqual(emptyLibraryState());expect(folders).toEqual(emptyFolderLibrary());
  expect(await AsyncStorage.getItem(backupKey)).toBeNull();expect(await AsyncStorage.getItem(marker)).toBeNull();
  jest.mocked(AsyncStorage.setItem).mockImplementation(actual);
});
test('normal load never resets or creates a pending marker',async()=>{
  const source={schemaVersion:1 as const,roots:[{id:'00000000-0000-4000-8000-000000000001',name:'Source',grant:'opaque'}],entries:[]};
  await AsyncStorage.setItem(folderKey,JSON.stringify(source));
  const [,folders]=await loadCatalogRecords();expect(folders.roots).toHaveLength(1);
  expect(await AsyncStorage.getItem(marker)).toBeNull();
});
test('unrecognized marker never authorizes reset',async()=>{
  await AsyncStorage.setItem(marker,'unknown');await AsyncStorage.setItem(libraryKey,'must not be modified');
  await expect(loadCatalogRecords()).rejects.toThrow('Unrecognized');
  expect(await AsyncStorage.getItem(libraryKey)).toBe('must not be modified');
});
