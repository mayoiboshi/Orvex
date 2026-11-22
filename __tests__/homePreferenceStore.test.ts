import AsyncStorage from '@react-native-async-storage/async-storage';

import {
  loadShowContinue,
  parseShowContinue,
  saveShowContinue,
} from '../src/settings/homePreferenceStore';

describe('home preferences', () => {
  beforeEach(async () => {
    await AsyncStorage.clear();
  });

  it('defaults to showing continue watching for missing or unsupported values', () => {
    expect(parseShowContinue(null)).toBe(true);
    expect(parseShowContinue('yes')).toBe(true);
  });

  it('persists and restores both states', async () => {
    await saveShowContinue(false);
    await expect(loadShowContinue()).resolves.toBe(false);

    await saveShowContinue(true);
    await expect(loadShowContinue()).resolves.toBe(true);
  });
});
