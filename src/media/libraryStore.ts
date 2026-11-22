import AsyncStorage from '@react-native-async-storage/async-storage';

import {
  emptyLibraryState,
  parseLibraryState,
  type LibraryStateV1,
} from './libraryState';

const LIBRARY_KEY = '@orvex/library/v1';

export async function loadLibrary(): Promise<LibraryStateV1> {
  const raw = await AsyncStorage.getItem(LIBRARY_KEY);
  if (raw === null) return emptyLibraryState();
  try {
    return parseLibraryState(JSON.parse(raw) as unknown);
  } catch {
    // Keep a corrupt snapshot isolated; the next successful write replaces it.
    return emptyLibraryState();
  }
}

export async function saveLibrary(state: LibraryStateV1): Promise<void> {
  await AsyncStorage.setItem(LIBRARY_KEY, JSON.stringify(state));
}

/** Caller drains its persistence queue before this explicit records-only reset. */
export async function resetLibraryRecords(): Promise<void> {
  const empty = JSON.stringify(emptyLibraryState());
  await AsyncStorage.setItem(LIBRARY_KEY, empty);
  if (await AsyncStorage.getItem(LIBRARY_KEY) !== empty) throw new Error('Library reset verification failed');
}
