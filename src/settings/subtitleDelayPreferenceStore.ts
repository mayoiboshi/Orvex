import AsyncStorage from '@react-native-async-storage/async-storage';

export const SUBTITLE_DELAY_MIN_SECONDS = -10;
export const SUBTITLE_DELAY_MAX_SECONDS = 10;
export const SUBTITLE_DELAY_STEP_SECONDS = 0.1;
const SUBTITLE_DELAY_KEY = '@orvex/settings/subtitle-delay/v1';
let writeQueue: Promise<void> = Promise.resolve();

export type SubtitleDelayPreference = {delaySeconds: number};

export const defaultSubtitleDelayPreference: SubtitleDelayPreference = {
  delaySeconds: 0,
};

export function normalizeSubtitleDelaySeconds(value: number): number {
  if (!Number.isFinite(value)) return 0;
  const clamped = Math.max(SUBTITLE_DELAY_MIN_SECONDS, Math.min(SUBTITLE_DELAY_MAX_SECONDS, value));
  const steps = Math.sign(clamped) * Math.round(Math.abs(clamped / SUBTITLE_DELAY_STEP_SECONDS));
  return Number((steps * SUBTITLE_DELAY_STEP_SECONDS).toFixed(1));
}

export function parseSubtitleDelayPreference(value: string | null): SubtitleDelayPreference {
  if (!value) return defaultSubtitleDelayPreference;
  try {
    const parsed: unknown = JSON.parse(value);
    if (typeof parsed !== 'object' || parsed === null) return defaultSubtitleDelayPreference;
    const delaySeconds = (parsed as {delaySeconds?: unknown}).delaySeconds;
    if (typeof delaySeconds !== 'number' || !Number.isFinite(delaySeconds) ||
        delaySeconds < SUBTITLE_DELAY_MIN_SECONDS || delaySeconds > SUBTITLE_DELAY_MAX_SECONDS) {
      return defaultSubtitleDelayPreference;
    }
    return {delaySeconds: normalizeSubtitleDelaySeconds(delaySeconds)};
  } catch {
    return defaultSubtitleDelayPreference;
  }
}

export async function loadSubtitleDelayPreference(): Promise<SubtitleDelayPreference> {
  await writeQueue.catch(() => undefined);
  return parseSubtitleDelayPreference(await AsyncStorage.getItem(SUBTITLE_DELAY_KEY));
}

export async function saveSubtitleDelayPreference(delaySeconds: number): Promise<void> {
  const preference = {delaySeconds: normalizeSubtitleDelaySeconds(delaySeconds)};
  const write = writeQueue
    .catch(() => undefined)
    .then(() => AsyncStorage.setItem(SUBTITLE_DELAY_KEY, JSON.stringify(preference)));
  writeQueue = write;
  await write;
}
