import AsyncStorage from '@react-native-async-storage/async-storage';

import {
  emptyLibraryState,
  parseLibraryState,
  type LibraryStateV1,
} from './libraryState';

const LIBRARY_KEY = '@orvex/library/v1';
let writeQueue: Promise<void> = Promise.resolve();

export type LibraryStorageProtectionReason = 'corruptSnapshot' | 'unsupportedSchema';

/** Raised when @orvex/library/v1 cannot be parsed or uses an unsupported schema version. */
export class LibraryStorageProtectionError extends Error {
  readonly reason: LibraryStorageProtectionReason;

  constructor(reason: LibraryStorageProtectionReason, message: string) {
    super(message);
    this.name = 'LibraryStorageProtectionError';
    this.reason = reason;
  }
}

type StoredLibraryInspection =
  | {kind: 'empty'}
  | {kind: 'corrupt'}
  | {kind: 'unsupportedSchema'}
  | {kind: 'valid'; state: LibraryStateV1};

function inspectStoredLibrary(raw: string | null): StoredLibraryInspection {
  if (raw === null) return {kind: 'empty'};
  let parsed: unknown;
  try {
    parsed = JSON.parse(raw) as unknown;
  } catch {
    return {kind: 'corrupt'};
  }
  if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed) || (parsed as {schemaVersion?: unknown}).schemaVersion !== 1) {
    return {kind: 'unsupportedSchema'};
  }
  const record = parsed as {media?: unknown; history?: unknown};
  if (!Array.isArray(record.media) || !Array.isArray(record.history)) {
    return {kind: 'corrupt'};
  }
  return {kind: 'valid', state: parseLibraryState(parsed)};
}

function enqueueLibraryOp<T>(action: () => Promise<T>): Promise<T> {
  const result = writeQueue.catch(() => undefined).then(action);
  writeQueue = result.then(() => undefined, () => undefined);
  return result;
}

export async function loadLibrary(): Promise<LibraryStateV1> {
  return enqueueLibraryOp(async () => {
    const inspected = inspectStoredLibrary(await AsyncStorage.getItem(LIBRARY_KEY));
    if (inspected.kind === 'empty') return emptyLibraryState();
    if (inspected.kind === 'corrupt') {
      throw new LibraryStorageProtectionError(
        'corruptSnapshot',
        'Library snapshot is corrupt; refusing to treat it as empty.',
      );
    }
    if (inspected.kind === 'unsupportedSchema') {
      throw new LibraryStorageProtectionError(
        'unsupportedSchema',
        'Library uses an unsupported schema; refusing to treat it as empty.',
      );
    }
    return inspected.state;
  });
}

export async function saveLibrary(state: LibraryStateV1): Promise<void> {
  await enqueueLibraryOp(async () => {
    const raw = await AsyncStorage.getItem(LIBRARY_KEY);
    const inspected = inspectStoredLibrary(raw);
    if (inspected.kind === 'corrupt') {
      throw new LibraryStorageProtectionError(
        'corruptSnapshot',
        'Library snapshot is corrupt; refusing to overwrite it.',
      );
    }
    if (inspected.kind === 'unsupportedSchema') {
      throw new LibraryStorageProtectionError(
        'unsupportedSchema',
        'Library uses an unsupported schema; refusing to overwrite it.',
      );
    }
    const nextJson = JSON.stringify(state);
    if (raw === nextJson) return;
    await AsyncStorage.setItem(LIBRARY_KEY, nextJson);
  });
}

/** Caller drains its persistence queue before this explicit records-only reset. */
export async function resetLibraryRecords(): Promise<void> {
  await enqueueLibraryOp(async () => {
    const empty = JSON.stringify(emptyLibraryState());
    await AsyncStorage.setItem(LIBRARY_KEY, empty);
    if (await AsyncStorage.getItem(LIBRARY_KEY) !== empty) throw new Error('Library reset verification failed');
  });
}
