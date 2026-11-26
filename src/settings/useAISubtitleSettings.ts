import {useCallback, useEffect, useRef, useState} from 'react';
import {
  cancelAISubtitleModelDownload,
  clearAllAISubtitleModels,
  clearCachedAISubtitles,
  defaultAISubtitleRuntimeState,
  deleteAISubtitleModel,
  downloadAISubtitleModel,
  getAISubtitleState,
  hasNativeAISubtitlesModule,
  setAISubtitlePreferences,
  subscribeAISubtitleState,
  type AISubtitleMirrorSource,
  type AISubtitleOutputMode,
  type AISubtitleRuntimeState,
  type AISubtitleSourceLanguage,
} from '../subtitles/aiSubtitles';

export function useAISubtitleSettings() {
  const [state, setState] = useState<AISubtitleRuntimeState>(() => defaultAISubtitleRuntimeState());
  const [actionIssue, setActionIssue] = useState('');
  const supported = hasNativeAISubtitlesModule();
  const mountedRef = useRef(true);

  useEffect(() => {
    mountedRef.current = true;
    let active = true;
    if (!supported) {
      return () => {
        mountedRef.current = false;
      };
    }
    getAISubtitleState()
      .then(next => {
        if (active && mountedRef.current) setState(next);
      })
      .catch(() => {});
    const unsubscribe = subscribeAISubtitleState(next => {
      if (active && mountedRef.current) setState(next);
    });
    return () => {
      active = false;
      mountedRef.current = false;
      unsubscribe();
    };
  }, [supported]);

  const selectModel = useCallback(async (modelId: string) => {
    setActionIssue('');
    try {
      const next = await setAISubtitlePreferences({modelId});
      if (mountedRef.current) setState(next);
    } catch (e) {
      if (mountedRef.current) setActionIssue(e instanceof Error ? e.message : '切换 AI 模型失败');
    }
  }, []);

  const selectTranslationModel = useCallback(async (translationModelId: string) => {
    setActionIssue('');
    try {
      const next = await setAISubtitlePreferences({translationModelId});
      if (mountedRef.current) setState(next);
    } catch (e) {
      if (mountedRef.current) setActionIssue(e instanceof Error ? e.message : '切换翻译引擎失败');
    }
  }, []);

  const selectOutputMode = useCallback(async (outputMode: AISubtitleOutputMode) => {
    setActionIssue('');
    try {
      const next = await setAISubtitlePreferences({outputMode});
      if (mountedRef.current) setState(next);
    } catch (e) {
      if (mountedRef.current) setActionIssue(e instanceof Error ? e.message : '切换输出模式失败');
    }
  }, []);

  const selectSourceLanguage = useCallback(async (sourceLanguage: AISubtitleSourceLanguage) => {
    setActionIssue('');
    try {
      const next = await setAISubtitlePreferences({sourceLanguage});
      if (mountedRef.current) setState(next);
    } catch (e) {
      if (mountedRef.current) setActionIssue(e instanceof Error ? e.message : '切换识别语言失败');
    }
  }, []);

  const selectMirrorSource = useCallback(async (mirrorSource: AISubtitleMirrorSource) => {
    setActionIssue('');
    try {
      const next = await setAISubtitlePreferences({mirrorSource});
      if (mountedRef.current) setState(next);
    } catch (e) {
      if (mountedRef.current) setActionIssue(e instanceof Error ? e.message : '切换下载源失败');
    }
  }, []);

  const toggleDownloadModel = useCallback(
    async (modelId: string) => {
      setActionIssue('');
      const asrTarget = state.models.find(item => item.id === modelId);
      const transTarget = state.translationModels.find(item => item.id === modelId);
      const target = asrTarget ?? transTarget;
      if (!target) return;
      if (target.status === 'downloading') {
        try {
          const next = await cancelAISubtitleModelDownload(modelId);
          if (mountedRef.current) setState(next);
        } catch (e) {
          if (mountedRef.current) setActionIssue(e instanceof Error ? e.message : '取消下载失败');
        }
        return;
      }
      if (target.status === 'downloaded') {
        try {
          const next = await setAISubtitlePreferences(
            transTarget ? {translationModelId: modelId} : {modelId},
          );
          if (mountedRef.current) setState(next);
        } catch (e) {
          if (mountedRef.current) setActionIssue(e instanceof Error ? e.message : '切换模型失败');
        }
        return;
      }
      try {
        const next = await downloadAISubtitleModel(modelId);
        if (mountedRef.current) setState(next);
      } catch (e) {
        if (mountedRef.current) setActionIssue(e instanceof Error ? e.message : '模型下载失败，可尝试切换下载源');
      }
    },
    [state.models, state.translationModels],
  );

  const deleteModel = useCallback(async (modelId: string) => {
    setActionIssue('');
    try {
      const next = await deleteAISubtitleModel(modelId);
      if (mountedRef.current) setState(next);
    } catch (e) {
      if (mountedRef.current) setActionIssue(e instanceof Error ? e.message : '删除模型失败');
    }
  }, []);

  const clearModels = useCallback(async () => {
    setActionIssue('');
    try {
      const next = await clearAllAISubtitleModels();
      if (mountedRef.current) setState(next);
    } catch (e) {
      if (mountedRef.current) setActionIssue(e instanceof Error ? e.message : '清理模型失败');
    }
  }, []);

  const clearCachedSubtitles = useCallback(async () => {
    setActionIssue('');
    try {
      const next = await clearCachedAISubtitles();
      if (mountedRef.current) setState(next);
    } catch (e) {
      if (mountedRef.current) setActionIssue(e instanceof Error ? e.message : '清空 AI 字幕缓存失败');
    }
  }, []);

  return {
    supported,
    state,
    actionIssue,
    selectModel,
    selectTranslationModel,
    selectOutputMode,
    selectSourceLanguage,
    selectMirrorSource,
    toggleDownloadModel,
    deleteModel,
    clearModels,
    clearCachedSubtitles,
  };
}
