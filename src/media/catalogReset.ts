import AsyncStorage from '@react-native-async-storage/async-storage';
import {clearSubtitleDirectoryTrust} from '../subtitles/subtitleDirectoryTrustStore';
import {loadLibrary, resetLibraryRecords} from './libraryStore';
import {loadFolderLibrary, resetFolderLibrary} from './folderLibrary';
import {resetFileReferenceGrants} from './fileReferenceStore';

// Intent only, never a backup. Created only after the explicit destructive confirmation.
export class CatalogResetRecoveryError extends Error {}
const RESET_PENDING = '@orvex/catalog-reset/pending-v1';
let queue: Promise<unknown> = Promise.resolve();
function serialized<T>(action: () => Promise<T>): Promise<T> {
  const result = queue.catch(() => undefined).then(action);
  queue = result;
  return result;
}
async function finishReset() {
  await clearSubtitleDirectoryTrust();
  await resetFolderLibrary();
  await resetLibraryRecords();
  await resetFileReferenceGrants();
  const library = await loadLibrary();
  const folders = await loadFolderLibrary();
  if (library.media.length || library.history.length || folders.roots.length || folders.entries.length) {
    throw new Error('Catalog reset verification failed');
  }
  await AsyncStorage.removeItem(RESET_PENDING);
}
export async function resetCatalogRecords(): Promise<void> {
  return serialized(async () => {
    await AsyncStorage.setItem(RESET_PENDING, 'confirmed');
    await finishReset();
  });
}
export async function loadCatalogRecords() {
  // Resume a confirmed interrupted reset before exposing any old persisted rows.
  return serialized(async () => {
    const pending = await AsyncStorage.getItem(RESET_PENDING);
    if (pending === 'confirmed') {
      try {await finishReset();} catch {throw new CatalogResetRecoveryError('Confirmed reset could not finish');}
    } else if (pending !== null) {
      throw new Error('Unrecognized catalog reset intent; records unchanged');
    }
    return Promise.all([loadLibrary(), loadFolderLibrary()] as const);
  });
}
