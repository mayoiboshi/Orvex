import AsyncStorage from '@react-native-async-storage/async-storage';

export const PLAYBACK_RATES = [0.5, 0.75, 1, 1.25, 1.5, 2] as const;
export type PlaybackRate = (typeof PLAYBACK_RATES)[number];
export type VideoFit = 'full' | 'fill';
export type ReopenBehavior = 'resume' | 'ask' | 'restart';

const PLAYER_PREFERENCES_KEY = '@orvex/settings/player-controls/v1';
let writeQueue: Promise<void> = Promise.resolve();

export type PlayerPreferences = {
  rate: PlaybackRate;
  fit: VideoFit;
  reopen?: ReopenBehavior;
  autoNext: boolean;
  touchGestures: boolean;
};

export const defaultPlayerPreferences: PlayerPreferences = {
  rate: 1,
  fit: 'full',
  reopen: 'resume',
  autoNext: false,
  touchGestures: true,
};

export function parsePlayerPreferences(value: string | null): PlayerPreferences {
  if (!value) return defaultPlayerPreferences;
  try {
    const parsed: unknown = JSON.parse(value);
    if (typeof parsed !== 'object' || parsed === null) {
      return defaultPlayerPreferences;
    }
    const candidate = parsed as {rate?: unknown; fit?: unknown; reopen?: unknown; autoNext?: unknown; touchGestures?: unknown};
    return {
      rate: PLAYBACK_RATES.includes(candidate.rate as PlaybackRate)
        ? (candidate.rate as PlaybackRate)
        : 1,
      fit: candidate.fit === 'fill' ? 'fill' : 'full',
      reopen: candidate.reopen === 'ask' || candidate.reopen === 'restart'
        ? candidate.reopen
        : 'resume',
      autoNext: candidate.autoNext === true,
      touchGestures: candidate.touchGestures !== false,
    };
  } catch {
    return defaultPlayerPreferences;
  }
}

export async function loadPlayerPreferences(): Promise<PlayerPreferences> {
  await writeQueue.catch(() => undefined);
  return parsePlayerPreferences(await AsyncStorage.getItem(PLAYER_PREFERENCES_KEY));
}

export async function savePlayerPreferences(
  preferences: PlayerPreferences,
): Promise<void> {
  const write = writeQueue
    .catch(() => undefined)
    .then(() => AsyncStorage.setItem(PLAYER_PREFERENCES_KEY, JSON.stringify(preferences)));
  writeQueue = write;
  await write;
}
