import AsyncStorage from '@react-native-async-storage/async-storage';

const SHOW_CONTINUE_KEY = '@orvex/settings/show-continue/v1';

export function parseShowContinue(value: string | null): boolean {
  return value !== 'false';
}

export async function loadShowContinue(): Promise<boolean> {
  return parseShowContinue(await AsyncStorage.getItem(SHOW_CONTINUE_KEY));
}

export async function saveShowContinue(showContinue: boolean): Promise<void> {
  await AsyncStorage.setItem(SHOW_CONTINUE_KEY, String(showContinue));
}
