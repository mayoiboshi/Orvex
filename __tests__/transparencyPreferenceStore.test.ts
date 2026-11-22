import AsyncStorage from '@react-native-async-storage/async-storage';

import {
  loadReduceTransparency,
  saveReduceTransparency,
} from '../src/settings/transparencyPreferenceStore';

beforeEach(async () => {
  await AsyncStorage.clear();
});

test('defaults to off and persists the user preference', async () => {
  await expect(loadReduceTransparency()).resolves.toBe(false);

  await saveReduceTransparency(true);
  await expect(loadReduceTransparency()).resolves.toBe(true);

  await saveReduceTransparency(false);
  await expect(loadReduceTransparency()).resolves.toBe(false);
});
