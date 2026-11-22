import AsyncStorage from '@react-native-async-storage/async-storage';
const KEY = '@orvex/settings/mini-player/v1';
let writes: Promise<void> = Promise.resolve();
export async function loadMiniPlayerEnabled(): Promise<boolean> {
  await writes.catch(() => undefined);
  return (await AsyncStorage.getItem(KEY)) !== 'false';
}
export function saveMiniPlayerEnabled(enabled: boolean): Promise<void> {
  const write = writes.catch(() => undefined).then(() => AsyncStorage.setItem(KEY, String(enabled)));
  writes = write;
  return write;
}
