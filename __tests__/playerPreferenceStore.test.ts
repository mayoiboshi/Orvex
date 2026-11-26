import AsyncStorage from '@react-native-async-storage/async-storage';
import {
  defaultPlayerPreferences,
  loadPlayerPreferences,
  parsePlayerPreferences,
  savePlayerPreferences,
} from '../src/settings/playerPreferenceStore';

beforeEach(async () => AsyncStorage.clear());

test('player preferences default to gestures and persist player settings', async () => {
  expect(parsePlayerPreferences(null)).toEqual(defaultPlayerPreferences);
  await savePlayerPreferences({rate: 1.5, fit: 'fill', autoNext: true, touchGestures: false});
  expect(await loadPlayerPreferences()).toEqual({rate: 1.5, fit: 'fill', reopen: 'resume', autoNext: true, touchGestures: false});
  expect(await AsyncStorage.getItem('@orvex/settings/player-controls/v1')).toBe(
    JSON.stringify({rate: 1.5, fit: 'fill', autoNext: true, touchGestures: false}),
  );
});

test('invalid settings fall back to supported values', () => {
  expect(parsePlayerPreferences('{"rate":9,"fit":"invalid"}')).toEqual({
    rate: 1,
    fit: 'full',
    reopen: 'resume',
    autoNext: false,
    touchGestures: true,
  });
  expect(parsePlayerPreferences('{"rate":3,"fit":"stretch","endMode":"listLoop"}')).toEqual({
    rate: 3,
    fit: 'stretch',
    reopen: 'resume',
    autoNext: true,
    endMode: 'listLoop',
    touchGestures: true,
  });
  expect(parsePlayerPreferences('{"rate":4,"fit":"full"}').rate).toBe(4);
  expect(parsePlayerPreferences('broken')).toEqual(defaultPlayerPreferences);
});

test('older preference blobs without auto-next or touch gestures keep compatible defaults', () => {
  expect(parsePlayerPreferences('{"rate":1.25,"fit":"fill","reopen":"ask"}')).toEqual({
    rate: 1.25,
    fit: 'fill',
    reopen: 'ask',
    autoNext: false,
    touchGestures: true,
  });
});
