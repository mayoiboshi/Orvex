import AsyncStorage from '@react-native-async-storage/async-storage';

import type {LibrarySortField} from '../media/librarySort';

export type LibrarySortPreference = {
  field: LibrarySortField;
  descending: boolean;
};

export const defaultLibrarySortPreference: LibrarySortPreference = {
  field: 'added',
  descending: true,
};

const LIBRARY_SORT_KEY = '@orvex/settings/library-sort/v1';

export function parseLibrarySortPreference(
  value: string | null,
): LibrarySortPreference {
  const [field, direction, extra] = value?.split(':') ?? [];
  if (
    extra !== undefined ||
    (field !== 'added' && field !== 'name') ||
    (direction !== 'asc' && direction !== 'desc')
  ) {
    return defaultLibrarySortPreference;
  }
  return {field, descending: direction === 'desc'};
}

export async function loadLibrarySortPreference(): Promise<LibrarySortPreference> {
  return parseLibrarySortPreference(await AsyncStorage.getItem(LIBRARY_SORT_KEY));
}

export async function saveLibrarySortPreference(
  preference: LibrarySortPreference,
): Promise<void> {
  const direction = preference.descending ? 'desc' : 'asc';
  await AsyncStorage.setItem(
    LIBRARY_SORT_KEY,
    `${preference.field}:${direction}`,
  );
}
