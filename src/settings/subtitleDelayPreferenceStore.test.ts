import AsyncStorage from '@react-native-async-storage/async-storage';

import {
  defaultSubtitleDelayPreference,
  loadSubtitleDelayPreference,
  normalizeSubtitleDelaySeconds,
  parseSubtitleDelayPreference,
  saveSubtitleDelayPreference,
} from './subtitleDelayPreferenceStore';

beforeEach(async () => AsyncStorage.clear());

test('subtitle delay defaults to zero and parses only finite in-range values', () => {
  expect(parseSubtitleDelayPreference(null)).toEqual(defaultSubtitleDelayPreference);
  expect(parseSubtitleDelayPreference('broken')).toEqual(defaultSubtitleDelayPreference);
  expect(parseSubtitleDelayPreference('{"delaySeconds":null}')).toEqual(defaultSubtitleDelayPreference);
  expect(parseSubtitleDelayPreference('{"delaySeconds":1e999}')).toEqual(defaultSubtitleDelayPreference);
  expect(parseSubtitleDelayPreference('{"delaySeconds":10.1}')).toEqual(defaultSubtitleDelayPreference);
  expect(parseSubtitleDelayPreference('{"delaySeconds":-10.1}')).toEqual(defaultSubtitleDelayPreference);
  expect(parseSubtitleDelayPreference('{"delaySeconds":-10}')).toEqual({delaySeconds: -10});
  expect(parseSubtitleDelayPreference('{"delaySeconds":10}')).toEqual({delaySeconds: 10});
  expect(parseSubtitleDelayPreference('{"delaySeconds":0.26}')).toEqual({delaySeconds: 0.3});
});

test('normalizes a draft to the supported range and 0.1 second steps', () => {
  expect(normalizeSubtitleDelaySeconds(-12)).toBe(-10);
  expect(normalizeSubtitleDelaySeconds(-0.26)).toBe(-0.3);
  expect(normalizeSubtitleDelaySeconds(0.04)).toBe(0);
  expect(normalizeSubtitleDelaySeconds(0.06)).toBe(0.1);
  expect(normalizeSubtitleDelaySeconds(12)).toBe(10);
  expect(normalizeSubtitleDelaySeconds(Number.NaN)).toBe(0);
});

test('persists subtitle delay in its own key', async () => {
  await saveSubtitleDelayPreference(-1.25);
  expect(await loadSubtitleDelayPreference()).toEqual({delaySeconds: -1.3});
  expect(await AsyncStorage.getItem('@orvex/settings/subtitle-delay/v1')).toBe(
    '{"delaySeconds":-1.3}',
  );
  expect(await AsyncStorage.getItem('@orvex/settings/player-controls/v1')).toBeNull();
});
