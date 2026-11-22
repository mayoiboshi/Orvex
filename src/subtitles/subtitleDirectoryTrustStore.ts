import AsyncStorage from '@react-native-async-storage/async-storage';
import {subtitleTrustKey, validSubtitleTrustScope, type SubtitleDirectoryTrustScope} from './subtitleDirectoryTrust';

const KEY = '@orvex/subtitle-directory-trust/v1';
const PENDING = '@orvex/subtitle-directory-trust/pending-v1';
const deniedScopes = new Set<string>();
const deniedRoots = new Set<string>();
const reconfirmed = new Map<string, string>();
let denyAll = false;
let revocationEpoch = 0;
const denied = (scope: SubtitleDirectoryTrustScope) => {
  const key = subtitleTrustKey(scope);
  return deniedScopes.has(key) || ((denyAll || deniedRoots.has(scope.rootId)) && !reconfirmed.has(key));
};
const revocationListeners = new Set<(rootId?: string) => void>();
export function onSubtitleDirectoryAuthorizationRevoked(listener: (rootId?: string) => void): () => void {
  revocationListeners.add(listener); return () => {revocationListeners.delete(listener);};
}
function notifyAuthorizationRevoked(rootId?: string) {for (const listener of revocationListeners) listener(rootId);}
type State = {schemaVersion: 1; scopes: SubtitleDirectoryTrustScope[]};
const snapshotScope = (scope: SubtitleDirectoryTrustScope): SubtitleDirectoryTrustScope => ({
  rootId: scope.rootId, rootIdentity: scope.rootIdentity, parent: scope.parent, workId: scope.workId,
});
let queue: Promise<unknown> = Promise.resolve();
const serial = <T,>(operation: () => Promise<T>): Promise<T> => {
  const result = queue.then(operation, operation);
  queue = result.then(() => undefined, () => undefined);
  return result;
};
async function readState(): Promise<State> {
  const raw = await AsyncStorage.getItem(KEY);
  if (raw === null) return {schemaVersion: 1, scopes: []};
  const value = JSON.parse(raw);
  if (value?.schemaVersion !== 1 || !Array.isArray(value.scopes) ||
      value.scopes.length > 10000 || !value.scopes.every(validSubtitleTrustScope)) {
    throw new Error('Unsupported subtitle directory trust data');
  }
  return {schemaVersion: 1, scopes: value.scopes.map((scope: SubtitleDirectoryTrustScope) => ({
    rootId: scope.rootId, rootIdentity: scope.rootIdentity, parent: scope.parent, workId: scope.workId,
  }))};
}

/** Interrupted confirmations only remove their own scope; recovery never restores a backup. */
async function recoverPending(): Promise<void> {
  const raw = await AsyncStorage.getItem(PENDING);
  if (raw === null) return;
  const pending = JSON.parse(raw);
  const scope = validSubtitleTrustScope(pending?.scope) ? pending.scope as SubtitleDirectoryTrustScope : undefined;
  const rootId = typeof pending?.rootId === 'string' && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(pending.rootId) ? pending.rootId : undefined;
  if (pending?.schemaVersion !== 1 || [!!scope, !!rootId, pending?.all === true].filter(Boolean).length !== 1) throw new Error('Invalid subtitle trust confirmation intent');
  const key = scope ? subtitleTrustKey(scope) : undefined;
  const state = await readState();
  state.scopes = state.scopes.filter(item => pending.all !== true && (rootId ? item.rootId !== rootId : subtitleTrustKey(item) !== key));
  await AsyncStorage.setItem(KEY, JSON.stringify(state));
  await AsyncStorage.removeItem(PENDING);
}
async function read(): Promise<State> {await recoverPending(); return readState();}

/** Fail closed. No backup fallback may resurrect revoked trust. */
export function isSubtitleDirectoryTrusted(scope: SubtitleDirectoryTrustScope): Promise<boolean> {
  const snapshot = snapshotScope(scope);
  return serial(async () => {
    try {const key = subtitleTrustKey(snapshot); const state = await read(); return !denied(snapshot) && state.scopes.some(item => subtitleTrustKey(item) === key);}
    catch {return false;}
  });
}

/** Call only for an explicit confirmation of this exact scope, never for smart-switch ON. */
export function confirmSubtitleDirectoryTrust(scope: SubtitleDirectoryTrustScope, isCurrent: () => boolean = () => true): Promise<void> {
  // Capture before queueing so caller mutation cannot broaden a confirmation.
  const consentEpoch = revocationEpoch;
  const snapshot = snapshotScope(scope);
  return serial(async () => {
    const key = subtitleTrustKey(snapshot);
    if (!isCurrent()) throw new Error('Subtitle confirmation expired');
    const state = await read();
    if (!isCurrent()) throw new Error('Subtitle confirmation expired');
    if (!denied(snapshot) && state.scopes.some(item => subtitleTrustKey(item) === key)) return;
    state.scopes = state.scopes.filter(item => subtitleTrustKey(item) !== key);
    if (state.scopes.length >= 10000) throw new Error('Subtitle directory trust limit reached');
    await AsyncStorage.setItem(PENDING, JSON.stringify({schemaVersion: 1, scope: snapshot}));
    if (!isCurrent()) {await recoverPending(); throw new Error('Subtitle confirmation expired');}
    state.scopes.push(snapshot);
    await AsyncStorage.setItem(KEY, JSON.stringify(state));
    if (!isCurrent()) {
      // A failed rollback keeps the durable marker; next read/restart removes only this scope.
      await recoverPending();
      throw new Error('Subtitle confirmation expired');
    }
    // Commit point: current explicit consent has passed the final check. Closing after
    // this point is navigation, not revocation; explicit revoke remains queued after us.
    await AsyncStorage.removeItem(PENDING);
    if (revocationEpoch === consentEpoch) {deniedScopes.delete(key); reconfirmed.set(key, snapshot.rootId);}
  });
}
export function revokeSubtitleDirectoryTrust(scope: SubtitleDirectoryTrustScope): Promise<void> {
  const snapshot = snapshotScope(scope);
  revocationEpoch += 1; deniedScopes.add(subtitleTrustKey(snapshot));
  return serial(async () => {
    const key = subtitleTrustKey(snapshot);
    const state = await read();
    await AsyncStorage.setItem(PENDING, JSON.stringify({schemaVersion: 1, scope: snapshot}));
    state.scopes = state.scopes.filter(item => subtitleTrustKey(item) !== key);
    await AsyncStorage.setItem(KEY, JSON.stringify(state));
    await AsyncStorage.removeItem(PENDING);
  });
}
/** Invoke when removing/replacing the existing folder authorization. */
export function revokeSubtitleDirectoryRootTrust(rootId: string): Promise<void> {
  revocationEpoch += 1; deniedRoots.add(rootId);
  for (const [key, id] of reconfirmed) if (id === rootId) reconfirmed.delete(key);
  notifyAuthorizationRevoked(rootId);
  return serial(async () => {
    const state = await read();
    await AsyncStorage.setItem(PENDING, JSON.stringify({schemaVersion: 1, rootId}));
    state.scopes = state.scopes.filter(item => item.rootId !== rootId);
    await AsyncStorage.setItem(KEY, JSON.stringify(state));
    await AsyncStorage.removeItem(PENDING);
  });
}
export function clearSubtitleDirectoryTrust(): Promise<void> {
  const clearEpoch = ++revocationEpoch; denyAll = true; reconfirmed.clear();
  notifyAuthorizationRevoked();
  return serial(async () => {
    await AsyncStorage.setItem(PENDING, JSON.stringify({schemaVersion: 1, all: true}));
    await AsyncStorage.removeItem(KEY); await AsyncStorage.removeItem(PENDING);
    if (await AsyncStorage.getItem(KEY) !== null || await AsyncStorage.getItem(PENDING) !== null) throw new Error('Subtitle trust clear verification failed');
    if (revocationEpoch === clearEpoch) {deniedScopes.clear(); deniedRoots.clear(); reconfirmed.clear(); denyAll = false;}
  });
}
