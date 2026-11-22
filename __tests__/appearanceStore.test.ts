import AsyncStorage from '@react-native-async-storage/async-storage';

import {
  loadAppearance,
  parseAppearance,
  saveAppearance,
} from '../src/settings/appearanceStore';

describe('appearance preference', () => {
  beforeEach(async () => {
    await AsyncStorage.clear();
  });

  it('defaults to system appearance for missing or unsupported values', () => {
    expect(parseAppearance(null)).toBe('system');
    expect(parseAppearance('sepia')).toBe('system');
  });

  it('persists and restores each supported appearance', async () => {
    for (const appearance of ['system', 'light', 'dark'] as const) {
      await saveAppearance(appearance);
      await expect(loadAppearance()).resolves.toBe(appearance);
    }
  });
});
