import AsyncStorage from '@react-native-async-storage/async-storage';

/** Private access credentials, not a media catalog or a source of recovered rows. */
export type FileReferenceGrant = {grant: string; canonicalIdentity?: string};
export type FileReferenceGrants = Record<string, FileReferenceGrant>;
const KEY = '@orvex/file-reference-grants/v1';
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const IDENTITY = /^v1:document:[^:]+:[0-9]+$/;
let queue: Promise<unknown> = Promise.resolve();

function serialized<T>(action: () => Promise<T>): Promise<T> {
  const result = queue.catch(() => undefined).then(action);
  queue = result;
  return result;
}
function object(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}
function cleanGrant(value: unknown): FileReferenceGrant {
  if (!object(value) || typeof value.grant !== 'string' || !value.grant ||
      (value.canonicalIdentity !== undefined &&
        (typeof value.canonicalIdentity !== 'string' || !IDENTITY.test(value.canonicalIdentity)))) {
    throw new Error('Invalid file reference authorization');
  }
  return {grant: value.grant, ...(value.canonicalIdentity === undefined ? {} : {canonicalIdentity: value.canonicalIdentity})};
}
async function read(): Promise<FileReferenceGrants> {
  const raw = await AsyncStorage.getItem(KEY);
  if (raw === null) return {};
  let stored: unknown;
  try {stored = JSON.parse(raw);} catch {throw new Error('File reference authorization store is unreadable');}
  if (!object(stored) || stored.schemaVersion !== 1 || !object(stored.grants)) {
    throw new Error('File reference authorization store is unreadable');
  }
  const grants: FileReferenceGrants = {};
  for (const [sourceId, value] of Object.entries(stored.grants)) {
    if (!UUID.test(sourceId)) throw new Error('Invalid file reference source ID');
    grants[sourceId] = cleanGrant(value);
  }
  return grants;
}
export function loadFileReferenceGrants(): Promise<FileReferenceGrants> {
  return serialized(read);
}
/** Save before publishing a catalog source. Orphan grants never publish media rows. */
export function saveFileReferenceGrant(sourceId: string, value: FileReferenceGrant): Promise<void> {
  // Capture the caller's value before any awaited operation.
  if (!UUID.test(sourceId)) return Promise.reject(new Error('Invalid file reference source ID'));
  let captured: FileReferenceGrant;
  try {captured = cleanGrant(value);} catch (error) {return Promise.reject(error);}
  return serialized(async () => {
    const grants = await read();
    const next = JSON.stringify({schemaVersion: 1, grants: {...grants, [sourceId]: captured}});
    await AsyncStorage.setItem(KEY, next);
    if (await AsyncStorage.getItem(KEY) !== next) throw new Error('File reference authorization save verification failed');
  });
}
/** Remove a single reference grant when the user deletes a dead reference from the library. */
export function removeFileReferenceGrant(sourceId: string): Promise<void> {
  if (!UUID.test(sourceId)) return Promise.resolve();
  return serialized(async () => {
    const grants = await read();
    if (!(sourceId in grants)) return;
    const rest = {...grants};
    delete rest[sourceId];
    const next = JSON.stringify({schemaVersion: 1, grants: rest});
    await AsyncStorage.setItem(KEY, next);
    if (await AsyncStorage.getItem(KEY) !== next) throw new Error('File reference authorization removal verification failed');
  });
}

/** The caller blocks new registrations before invoking the confirmed catalog reset. */
export function resetFileReferenceGrants(): Promise<void> {
  return serialized(async () => {
    await AsyncStorage.removeItem(KEY);
    if (await AsyncStorage.getItem(KEY) !== null) throw new Error('File reference authorization reset verification failed');
  });
}
