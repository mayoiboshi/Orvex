import AsyncStorage from '@react-native-async-storage/async-storage';
import {useCallback, useEffect, useRef, useState} from 'react';
import {defaultHomeModules, type HomeFilters, type HomeModule} from './homeModules';

export const HOME_MODULES_KEY = '@orvex/settings/home-modules/v1';
const MAX_CUSTOM = 12;
const object = (value: unknown): value is Record<string, unknown> => typeof value === 'object' && value !== null && !Array.isArray(value);
export function parseHomeModulePreferences(value: unknown): HomeModule[] {
  const defaults = defaultHomeModules();
  if (!object(value) || value.schemaVersion !== 1 || !Array.isArray(value.modules)) return defaults;
  const result: HomeModule[] = [];
  const ids = new Set<string>();
  let customs = 0;
  for (const row of value.modules) {
    if (!object(row) || typeof row.id !== 'string' || ids.has(row.id) || typeof row.visible !== 'boolean') continue;
    const builtin = defaults.find(item => item.id === row.id);
    if (builtin && row.kind === builtin.kind) {
      result.push({...builtin, visible: row.visible}); ids.add(row.id); continue;
    }
    if (row.kind !== 'smart' || !/^custom[-_:][a-zA-Z0-9_-]{1,80}$/.test(row.id) || customs >= MAX_CUSTOM ||
      typeof row.name !== 'string' || !row.name.trim() || row.name.trim().length > 40 || /[\p{Cc}]/u.test(row.name) || !object(row.filters)) continue;
    const filters = row.filters;
    if (!['all', 'file', 'folder'].includes(String(filters.source)) ||
      !['all', 'movie', 'series', 'unknown'].includes(String(filters.type)) ||
      !['all', 'unwatched', 'watching', 'completed'].includes(String(filters.watched))) continue;
    result.push({id: row.id, kind: 'smart', name: row.name.trim(), visible: row.visible,
      filters: {source: filters.source, type: filters.type, watched: filters.watched} as HomeFilters});
    ids.add(row.id); customs++;
  }
  return [...result, ...defaults.filter(item => !ids.has(item.id))];
}
export type HomePreferencesStorage = Pick<typeof AsyncStorage, 'getItem' | 'setItem'>;
/** All operations are serialized; failed writes leave the last successful disk value intact. */
export function createHomeModulePreferencesStore(storage: HomePreferencesStorage = AsyncStorage) {
  let loaded = false;
  let queue: Promise<unknown> = Promise.resolve();
  const enqueue = <T,>(action: () => Promise<T>): Promise<T> => {
    const next = queue.then(action, action); queue = next.catch(() => undefined); return next;
  };
  return {
    load: () => enqueue(async () => {
      const raw = await storage.getItem(HOME_MODULES_KEY);
      let parsed: unknown = null;
      if (raw !== null) { try { parsed = JSON.parse(raw); } catch { /* Recover in memory, never auto-overwrite. */ } }
      const modules = parseHomeModulePreferences(parsed);
      loaded = true;
      return modules;
    }),
    save: (modules: HomeModule[]) => {
      if (!loaded) return Promise.reject(new Error('首页设置尚未读取，请先重试读取。'));
      const clean = parseHomeModulePreferences({schemaVersion: 1, modules});
      const snapshot = JSON.stringify({schemaVersion: 1, modules: clean});
      return enqueue(async () => { await storage.setItem(HOME_MODULES_KEY, snapshot); });
    },
  };
}
const store = createHomeModulePreferencesStore();
export const loadHomeModulePreferences = store.load;
export const saveHomeModulePreferences = store.save;

/** Explicit sheet save: failed writes keep the last committed layout and allow retrying the draft. */
export function useHomeModulePreferences() {
  const [modules, setModules] = useState(defaultHomeModules);
  const [loaded, setLoaded] = useState(false);
  const [saving, setSaving] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const pending = useRef<HomeModule[] | null>(null);
  const mounted = useRef(false);
  const revision = useRef(0);
  const load = useCallback(async (): Promise<boolean> => {
    try {
      const value = await loadHomeModulePreferences();
      if (!mounted.current) return false;
      setModules(value); setLoaded(true); setError(null); return true;
    } catch {
      if (mounted.current) setError('无法读取首页设置，请重试。当前不会覆盖已保存布局。');
      return false;
    }
  }, []);
  useEffect(() => { mounted.current = true; load(); return () => { mounted.current = false; }; }, [load]);
  const update = useCallback(async (value: HomeModule[]): Promise<boolean> => {
    if (!loaded) return false;
    const clean = parseHomeModulePreferences({schemaVersion: 1, modules: value});
    pending.current = clean;
    const request = ++revision.current;
    setSaving(true);
    try {
      await saveHomeModulePreferences(clean);
      if (mounted.current && revision.current === request) {
        setModules(clean); setError(null); pending.current = null;
      }
      return true;
    } catch {
      if (mounted.current && revision.current === request) setError('首页设置未保存，原布局未改变。请重试保存。');
      return false;
    } finally {
      if (mounted.current && revision.current === request) setSaving(false);
    }
  }, [loaded]);
  const retry = useCallback(async (): Promise<boolean> => {
    if (!loaded) return load();
    return pending.current ? update(pending.current) : true;
  }, [load, loaded, update]);
  return {modules, loaded, saving, error, update, retry};
}
