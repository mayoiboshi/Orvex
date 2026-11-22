import AsyncStorage from '@react-native-async-storage/async-storage';
import {loadMiniPlayerEnabled, saveMiniPlayerEnabled} from '../src/settings/miniPlayerPreferenceStore';
const key = '@orvex/settings/mini-player/v1';
beforeEach(async () => {await AsyncStorage.clear(); jest.clearAllMocks();});
test('defaults on for missing/invalid value and restores explicit off', async () => {
  expect(await loadMiniPlayerEnabled()).toBe(true);
  await AsyncStorage.setItem(key, 'invalid'); expect(await loadMiniPlayerEnabled()).toBe(true);
  await saveMiniPlayerEnabled(false); expect(await loadMiniPlayerEnabled()).toBe(false);
  await saveMiniPlayerEnabled(true); expect(await loadMiniPlayerEnabled()).toBe(true);
});
test('serialized writes recover after error and do not alter player controls', async () => {
  await AsyncStorage.setItem('@orvex/settings/player-controls/v1', '{"rate":2}');
  jest.mocked(AsyncStorage.setItem).mockRejectedValueOnce(new Error('full'));
  await expect(saveMiniPlayerEnabled(false)).rejects.toThrow('full');
  await Promise.all([saveMiniPlayerEnabled(false), saveMiniPlayerEnabled(true)]);
  expect(await loadMiniPlayerEnabled()).toBe(true);
  expect(await AsyncStorage.getItem('@orvex/settings/player-controls/v1')).toBe('{"rate":2}');
});
