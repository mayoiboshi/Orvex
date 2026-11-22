import AsyncStorage from '@react-native-async-storage/async-storage';
import {
  defaultPlayerPreferences,
  getPlayerPreferencesSnapshot,
  loadPlayerPreferences,
  savePlayerPreferences,
  subscribePlayerPreferences,
  updatePlayerPreferences,
} from './playerPreferenceStore';

describe('playerPreferenceStore single source of truth', () => {
  beforeEach(async () => {
    await AsyncStorage.clear();
    await savePlayerPreferences(defaultPlayerPreferences);
  });

  test('sequential partial updates from settings and player never clobber sibling fields', async () => {
    const observed: boolean[] = [];
    const unsubscribe = subscribePlayerPreferences(() => {
      observed.push(getPlayerPreferencesSnapshot().autoNext);
    });
    try {
      await updatePlayerPreferences({autoNext: true, reopen: 'ask'});
      await updatePlayerPreferences({rate: 1.5});
      await updatePlayerPreferences({fit: 'fill'});
      const loaded = await loadPlayerPreferences();
      expect(loaded).toEqual({
        rate: 1.5,
        fit: 'fill',
        reopen: 'ask',
        autoNext: true,
        touchGestures: true,
      });
      expect(observed).toContain(true);
    } finally {
      unsubscribe();
    }
  });
});
