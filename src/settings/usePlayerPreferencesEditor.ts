import {useCallback, useEffect, useRef, useState, useSyncExternalStore} from 'react';
import {
  getPlayerPreferencesSnapshot,
  loadPlayerPreferences,
  subscribePlayerPreferences,
  updatePlayerPreferences,
  type PlayerPreferences,
} from './playerPreferenceStore';

export function usePlayerPreferencesEditor() {
  const preferences = useSyncExternalStore(
    subscribePlayerPreferences,
    getPlayerPreferencesSnapshot,
    getPlayerPreferencesSnapshot,
  );
  const [ready, setReady] = useState(false);
  const [issue, setIssue] = useState('');
  const revision = useRef(0);

  useEffect(() => {
    let active = true;
    const initialRevision = revision.current;
    loadPlayerPreferences()
      .then(() => {
        if (active && revision.current === initialRevision) {
          setReady(true);
        } else if (active) {
          setReady(true);
        }
      })
      .catch(() => {
        if (active) {
          setIssue('播放器偏好读取失败；使用默认速度和画面适配。');
          setReady(true);
        }
      });
    return () => {
      active = false;
    };
  }, []);

  const update = useCallback((patch: Partial<PlayerPreferences>) => {
    revision.current += 1;
    const saveRevision = revision.current;
    setIssue('');
    updatePlayerPreferences(patch)
      .then(() => {
        if (revision.current === saveRevision) setIssue('');
      })
      .catch(() => {
        if (revision.current === saveRevision) {
          setIssue('偏好保存失败；请检查设备可用空间后重试。');
        }
      });
  }, []);

  const save = useCallback((next: PlayerPreferences) => {
    update(next);
  }, [update]);

  return {preferences, ready, issue, save, update};
}
