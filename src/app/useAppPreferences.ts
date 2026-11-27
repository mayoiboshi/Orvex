import {useEffect, useRef, useState, useSyncExternalStore} from 'react';
import {AccessibilityInfo, Alert, AppState} from 'react-native';

import {loadAppearance, saveAppearance, type Appearance} from '../settings/appearanceStore';
import {loadShowContinue, saveShowContinue} from '../settings/homePreferenceStore';
import {
  defaultLibrarySortPreference,
  loadLibrarySortPreference,
  saveLibrarySortPreference,
} from '../settings/librarySortPreferenceStore';
import {loadMiniPlayerEnabled, saveMiniPlayerEnabled} from '../settings/miniPlayerPreferenceStore';
import {
  getPlayerPreferencesSnapshot,
  loadPlayerPreferences,
  subscribePlayerPreferences,
  updatePlayerPreferences,
  type ReopenBehavior,
} from '../settings/playerPreferenceStore';
import {loadReduceTransparency, saveReduceTransparency} from '../settings/transparencyPreferenceStore';

export function useAppPreferences(onMiniPlayerDisabledWhileBackgrounded: () => void) {
  const [librarySort, setLibrarySort] = useState(defaultLibrarySortPreference);
  const [appearance, setAppearance] = useState<Appearance>('system');
  const [appearanceIssue, setAppearanceIssue] = useState('');
  const [showContinue, setShowContinue] = useState(true);
  const [reduceTransparency, setReduceTransparency] = useState(false);
  const [systemReduceTransparency, setSystemReduceTransparency] = useState(false);
  const [transparencyPreferenceIssue, setTransparencyPreferenceIssue] = useState('');
  const [homePreferenceIssue, setHomePreferenceIssue] = useState('');
  const [miniPlayerEnabled, setMiniPlayerEnabled] = useState(true);
  const [miniPlayerReady, setMiniPlayerReady] = useState(false);
  const [miniPlayerIssue, setMiniPlayerIssue] = useState('');

  const sharedPreferences = useSyncExternalStore(
    subscribePlayerPreferences,
    getPlayerPreferencesSnapshot,
    getPlayerPreferencesSnapshot,
  );
  const reopenBehavior: ReopenBehavior = sharedPreferences.reopen ?? 'resume';
  const touchGestures = sharedPreferences.touchGestures;

  const miniPreferenceRevision = useRef(0);
  const appearanceQueueRef = useRef<Promise<void>>(Promise.resolve());
  const appearanceRevisionRef = useRef(0);
  const homePreferenceQueueRef = useRef<Promise<void>>(Promise.resolve());
  const homePreferenceRevisionRef = useRef(0);
  const transparencyQueueRef = useRef<Promise<void>>(Promise.resolve());
  const transparencyRevisionRef = useRef(0);
  const librarySortQueueRef = useRef<Promise<void>>(Promise.resolve());
  const librarySortRevisionRef = useRef(0);
  const miniDisableCallbackRef = useRef(onMiniPlayerDisabledWhileBackgrounded);
  miniDisableCallbackRef.current = onMiniPlayerDisabledWhileBackgrounded;

  useEffect(() => {
    let active = true;
    const revision = appearanceRevisionRef.current;
    loadAppearance()
      .then(savedAppearance => {
        if (active && appearanceRevisionRef.current === revision) {
          setAppearance(savedAppearance);
        }
      })
      .catch(() => {
        if (active) {
          setAppearanceIssue('外观偏好读取失败；当前按系统外观显示。');
        }
      });
    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    loadPlayerPreferences().catch(() => undefined);
  }, []);

  useEffect(() => {
    let active = true;
    let accessibilityRevision = 0;
    const refreshSystemPreference = () => {
      const revision = accessibilityRevision;
      AccessibilityInfo.isReduceTransparencyEnabled()
        .then(enabled => {
          if (active && accessibilityRevision === revision) {
            setSystemReduceTransparency(enabled);
          }
        })
        .catch(() => {
          if (active && accessibilityRevision === revision) {
            setSystemReduceTransparency(false);
          }
        });
    };

    refreshSystemPreference();
    const accessibilitySubscription = AccessibilityInfo.addEventListener(
      'reduceTransparencyChanged',
      enabled => {
        accessibilityRevision += 1;
        setSystemReduceTransparency(enabled);
      },
    );
    const appStateSubscription = AppState.addEventListener('change', state => {
      if (state === 'active') refreshSystemPreference();
    });
    return () => {
      active = false;
      accessibilitySubscription.remove();
      appStateSubscription.remove();
    };
  }, []);

  useEffect(() => {
    let active = true;
    const revision = transparencyRevisionRef.current;
    loadReduceTransparency()
      .then(savedValue => {
        if (active && transparencyRevisionRef.current === revision) {
          setReduceTransparency(savedValue);
        }
      })
      .catch(() => undefined);
    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    let active = true;
    const revision = homePreferenceRevisionRef.current;
    loadShowContinue()
      .then(savedValue => {
        if (active && homePreferenceRevisionRef.current === revision) {
          setShowContinue(savedValue);
        }
      })
      .catch(() => {
        if (active && homePreferenceRevisionRef.current === revision) {
          setHomePreferenceIssue('首页偏好读取失败；当前仍显示继续观看。');
        }
      });
    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    let active = true;
    const revision = librarySortRevisionRef.current;
    loadLibrarySortPreference()
      .then(saved => {
        if (active && librarySortRevisionRef.current === revision) {
          setLibrarySort(saved);
        }
      })
      .catch(() => undefined);
    return () => {
      active = false;
    };
  }, []);

  useEffect(() => {
    let active = true;
    const revision = miniPreferenceRevision.current;
    loadMiniPlayerEnabled()
      .then(enabled => {
        if (active && revision === miniPreferenceRevision.current) setMiniPlayerEnabled(enabled);
      })
      .catch(() => {
        if (active) setMiniPlayerIssue('迷你播放器偏好读取失败；本次默认开启。');
      })
      .finally(() => {
        if (active) setMiniPlayerReady(true);
      });
    return () => {
      active = false;
    };
  }, []);

  function changeLibrarySort(next: typeof librarySort) {
    librarySortRevisionRef.current += 1;
    const revision = librarySortRevisionRef.current;
    setLibrarySort(next);
    librarySortQueueRef.current = librarySortQueueRef.current
      .catch(() => undefined)
      .then(() => saveLibrarySortPreference(next))
      .catch(() => {
        if (librarySortRevisionRef.current === revision) {
          Alert.alert('排序偏好未能保存', '请检查设备可用空间后重试。');
        }
      });
  }

  function changeReopenBehavior(behavior: ReopenBehavior) {
    if (getPlayerPreferencesSnapshot().reopen !== behavior) {
      updatePlayerPreferences({reopen: behavior}).catch(() => undefined);
    }
  }

  function changeAutoNext(enabled: boolean) {
    if (getPlayerPreferencesSnapshot().autoNext !== enabled) {
      updatePlayerPreferences({autoNext: enabled}).catch(() => undefined);
    }
  }

  function changeTouchGestures(enabled: boolean) {
    if (getPlayerPreferencesSnapshot().touchGestures !== enabled) {
      updatePlayerPreferences({touchGestures: enabled}).catch(() => undefined);
    }
  }

  function changeAppearance(next: Appearance) {
    appearanceRevisionRef.current += 1;
    const revision = appearanceRevisionRef.current;
    setAppearance(next);
    setAppearanceIssue('');
    appearanceQueueRef.current = appearanceQueueRef.current
      .catch(() => undefined)
      .then(() => saveAppearance(next))
      .then(() => {
        if (appearanceRevisionRef.current === revision) {
          setAppearanceIssue('');
        }
      })
      .catch(() => {
        if (appearanceRevisionRef.current === revision) {
          setAppearanceIssue('外观偏好保存失败；请检查设备可用空间后重试。');
        }
      });
  }

  function changeShowContinue(next: boolean) {
    homePreferenceRevisionRef.current += 1;
    const revision = homePreferenceRevisionRef.current;
    setShowContinue(next);
    setHomePreferenceIssue('');
    homePreferenceQueueRef.current = homePreferenceQueueRef.current
      .catch(() => undefined)
      .then(() => saveShowContinue(next))
      .then(() => {
        if (homePreferenceRevisionRef.current === revision) {
          setHomePreferenceIssue('');
        }
      })
      .catch(() => {
        if (homePreferenceRevisionRef.current === revision) {
          setHomePreferenceIssue('首页偏好保存失败；请检查设备可用空间后重试。');
        }
      });
  }

  function changeReduceTransparency(next: boolean) {
    transparencyRevisionRef.current += 1;
    const revision = transparencyRevisionRef.current;
    setReduceTransparency(next);
    setTransparencyPreferenceIssue('');
    transparencyQueueRef.current = transparencyQueueRef.current
      .catch(() => undefined)
      .then(() => saveReduceTransparency(next))
      .then(() => {
        if (transparencyRevisionRef.current === revision) {
          setTransparencyPreferenceIssue('');
        }
      })
      .catch(() => {
        if (transparencyRevisionRef.current === revision) {
          setTransparencyPreferenceIssue('偏好保存失败；请检查设备可用空间后重试。');
        }
      });
  }

  function changeMiniPlayerEnabled(enabled: boolean) {
    const revision = ++miniPreferenceRevision.current;
    setMiniPlayerEnabled(enabled);
    setMiniPlayerIssue('');
    if (!enabled) miniDisableCallbackRef.current();
    saveMiniPlayerEnabled(enabled).catch(() => {
      if (revision === miniPreferenceRevision.current) setMiniPlayerIssue('偏好保存失败；本次已生效，重启后可能恢复原设置。');
    });
  }

  return {
    librarySort,
    appearance,
    appearanceIssue,
    showContinue,
    reduceTransparency,
    systemReduceTransparency,
    transparencyPreferenceIssue,
    homePreferenceIssue,
    miniPlayerEnabled,
    miniPlayerReady,
    miniPlayerIssue,
    sharedPreferences,
    reopenBehavior,
    touchGestures,
    changeLibrarySort,
    changeReopenBehavior,
    changeAutoNext,
    changeTouchGestures,
    changeAppearance,
    changeShowContinue,
    changeReduceTransparency,
    changeMiniPlayerEnabled,
  };
}
