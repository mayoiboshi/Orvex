import {NativeModules} from 'react-native';

type NativeSecureStoreModule = {
  getSecret(key: string): Promise<string | null>;
  setSecret(key: string, value: string): Promise<void>;
  deleteSecret(key: string): Promise<void>;
};

const fallbackSecrets = new Map<string, string>();

function nativeModule(): NativeSecureStoreModule | null {
  const mod = NativeModules?.OrvexSecureStore as NativeSecureStoreModule | undefined;
  if (
    mod &&
    typeof mod.getSecret === 'function' &&
    typeof mod.setSecret === 'function' &&
    typeof mod.deleteSecret === 'function'
  ) {
    return mod;
  }
  return null;
}

export async function getSecret(key: string): Promise<string | null> {
  if (!key) return null;
  const mod = nativeModule();
  if (mod) return mod.getSecret(key);
  return fallbackSecrets.get(key) ?? null;
}

export async function setSecret(key: string, value: string): Promise<void> {
  if (!key) return;
  const mod = nativeModule();
  if (mod) {
    await mod.setSecret(key, value);
    return;
  }
  if (!value) {
    fallbackSecrets.delete(key);
  } else {
    fallbackSecrets.set(key, value);
  }
}

export async function deleteSecret(key: string): Promise<void> {
  if (!key) return;
  const mod = nativeModule();
  if (mod) {
    await mod.deleteSecret(key);
    return;
  }
  fallbackSecrets.delete(key);
}

/** Test-only helper for resetting the in-memory Keychain fallback between Jest specs. */
export function clearFallbackSecretStoreForTests(): void {
  fallbackSecrets.clear();
}
