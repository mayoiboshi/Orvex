import {useEffect, useRef, useState} from 'react';
import {defaultPlayerPreferences, loadPlayerPreferences, savePlayerPreferences, type PlayerPreferences} from './playerPreferenceStore';

export function usePlayerPreferencesEditor() {
  const [preferences, setPreferences] = useState(defaultPlayerPreferences);
  const [ready, setReady] = useState(false);
  const [issue, setIssue] = useState('');
  const revision = useRef(0);

  useEffect(() => {
    let active = true;
    const initialRevision = revision.current;
    loadPlayerPreferences()
      .then(saved => {
        if (active && revision.current === initialRevision) {
          setPreferences(saved);
          setReady(true);
        }
      })
      .catch(() => {
        if (active && revision.current === initialRevision) {
          setIssue('播放器偏好读取失败；使用默认速度和画面适配。');
          setReady(true);
        }
      });
    return () => {
      active = false;
    };
  }, []);

  function save(next: PlayerPreferences) {
    revision.current += 1;
    const saveRevision = revision.current;
    setPreferences(next);
    setIssue('');
    savePlayerPreferences(next)
      .then(() => {
        if (revision.current === saveRevision) setIssue('');
      })
      .catch(() => {
        if (revision.current === saveRevision) {
          setIssue('偏好保存失败；请检查设备可用空间后重试。');
        }
      });
  }

  return {preferences, ready, issue, save};
}
