import AsyncStorage from '@react-native-async-storage/async-storage';

const REDUCE_TRANSPARENCY_KEY = '@orvex/settings/reduce-transparency/v1';

export async function loadReduceTransparency(): Promise<boolean> {
  return (await AsyncStorage.getItem(REDUCE_TRANSPARENCY_KEY)) === 'true';
}

export async function saveReduceTransparency(value: boolean): Promise<void> {
  await AsyncStorage.setItem(REDUCE_TRANSPARENCY_KEY, String(value));
}
