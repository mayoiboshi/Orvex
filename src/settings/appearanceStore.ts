import AsyncStorage from '@react-native-async-storage/async-storage';

export type Appearance = 'system' | 'light' | 'dark';

const APPEARANCE_KEY = '@orvex/settings/appearance/v1';

export function parseAppearance(value: string | null): Appearance {
  return value === 'light' || value === 'dark' ? value : 'system';
}

export async function loadAppearance(): Promise<Appearance> {
  return parseAppearance(await AsyncStorage.getItem(APPEARANCE_KEY));
}

export async function saveAppearance(appearance: Appearance): Promise<void> {
  await AsyncStorage.setItem(APPEARANCE_KEY, appearance);
}
