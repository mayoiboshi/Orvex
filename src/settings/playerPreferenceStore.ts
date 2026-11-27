import AsyncStorage from '@react-native-async-storage/async-storage';

export const PLAYBACK_RATES = [0.5, 0.75, 1, 1.25, 1.5, 2, 3, 4] as const;
export type PlaybackRate = (typeof PLAYBACK_RATES)[number];
export type VideoFit = 'full' | 'stretch' | 'fill';
export type ReopenBehavior = 'resume' | 'ask' | 'restart';
export type PlaybackEndMode = 'pause' | 'next' | 'listLoop' | 'singleLoop';

export function resolvePlaybackEndMode(
  preferences: Pick<PlayerPreferences, 'autoNext' | 'endMode'>,
): PlaybackEndMode {
  if (
    preferences.endMode === 'pause' ||
    preferences.endMode === 'next' ||
    preferences.endMode === 'listLoop' ||
    preferences.endMode === 'singleLoop'
  ) {
    return preferences.endMode;
  }
  return preferences.autoNext ? 'next' : 'pause';
}

const PLAYER_PREFERENCES_KEY = '@orvex/settings/player-controls/v1';
let writeQueue: Promise<void> = Promise.resolve();
let snapshot: PlayerPreferences = {rate: 1, fit: 'full', reopen: 'resume', autoNext: false, touchGestures: true};
let storeRevision = 0;
const listeners = new Set<() => void>();

function notifyListeners() {
  listeners.forEach(listener => listener());
}

export type PlayerPreferences = {
  rate: PlaybackRate;
  fit: VideoFit;
  reopen?: ReopenBehavior;
  autoNext: boolean;
  endMode?: PlaybackEndMode;
  touchGestures: boolean;
};

export const defaultPlayerPreferences: PlayerPreferences = {
  rate: 1,
  fit: 'full',
  reopen: 'resume',
  autoNext: false,
  touchGestures: true,
};

export function getPlayerPreferencesSnapshot(): PlayerPreferences {
  return snapshot;
}

export function subscribePlayerPreferences(listener: () => void): () => void {
  listeners.add(listener);
  return () => {
    listeners.delete(listener);
  };
}

export function parsePlayerPreferences(value: string | null): PlayerPreferences {
  if (!value) return defaultPlayerPreferences;
  try {
    const parsed: unknown = JSON.parse(value);
    if (typeof parsed !== 'object' || parsed === null) {
      return defaultPlayerPreferences;
    }
    const candidate = parsed as {rate?: unknown; fit?: unknown; reopen?: unknown; autoNext?: unknown; endMode?: unknown; touchGestures?: unknown};
    const parsedEndMode: PlaybackEndMode | undefined =
      candidate.endMode === 'pause' ||
      candidate.endMode === 'next' ||
      candidate.endMode === 'listLoop' ||
      candidate.endMode === 'singleLoop'
        ? candidate.endMode
        : undefined;
    return {
      rate: PLAYBACK_RATES.includes(candidate.rate as PlaybackRate)
        ? (candidate.rate as PlaybackRate)
        : 1,
      fit: candidate.fit === 'fill' || candidate.fit === 'stretch' ? candidate.fit : 'full',
      reopen: candidate.reopen === 'ask' || candidate.reopen === 'restart'
        ? candidate.reopen
        : 'resume',
      autoNext: parsedEndMode
        ? parsedEndMode === 'next' || parsedEndMode === 'listLoop'
        : candidate.autoNext === true,
      ...(parsedEndMode === undefined ? {} : {endMode: parsedEndMode}),
      touchGestures: candidate.touchGestures !== false,
    };
  } catch {
    return defaultPlayerPreferences;
  }
}

export async function loadPlayerPreferences(): Promise<PlayerPreferences> {
  const readRevision = storeRevision;
  await writeQueue.catch(() => undefined);
  const parsed = parsePlayerPreferences(await AsyncStorage.getItem(PLAYER_PREFERENCES_KEY));
  if (storeRevision === readRevision) {
    snapshot = parsed;
    notifyListeners();
  }
  return snapshot;
}

export async function savePlayerPreferences(
  preferences: PlayerPreferences,
): Promise<void> {
  storeRevision += 1;
  snapshot = {
    ...preferences,
    ...(preferences.reopen === undefined ? {} : {reopen: preferences.reopen}),
  };
  notifyListeners();
  const write = writeQueue
    .catch(() => undefined)
    .then(() => AsyncStorage.setItem(PLAYER_PREFERENCES_KEY, JSON.stringify(preferences)));
  writeQueue = write;
  await write;
}

/** Merge a partial patch onto the latest shared preferences snapshot without clobbering sibling fields. */
export async function updatePlayerPreferences(
  patch: Partial<PlayerPreferences>,
): Promise<PlayerPreferences> {
  const syncedAutoNext = patch.endMode !== undefined
    ? patch.endMode === 'next' || patch.endMode === 'listLoop'
    : (patch.autoNext ?? snapshot.autoNext);
  const syncedEndMode = patch.endMode !== undefined
    ? patch.endMode
    : patch.autoNext !== undefined && snapshot.endMode !== undefined
      ? (patch.autoNext ? 'next' : 'pause')
      : snapshot.endMode;
  const next: PlayerPreferences = {
    ...snapshot,
    ...patch,
    autoNext: syncedAutoNext,
    ...(syncedEndMode === undefined ? {} : {endMode: syncedEndMode}),
    reopen: (patch.reopen ?? snapshot.reopen) ?? 'resume',
  };
  await savePlayerPreferences(next);
  return next;
}
