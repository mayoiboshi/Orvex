import React from 'react';
import TestRenderer, {act} from 'react-test-renderer';
import AsyncStorage from '@react-native-async-storage/async-storage';
import {NativeSettings, type NativeSettingsProps} from '../src/settings/NativeSettings';
import NativeSettingsView from '../specs/OrvexSettingsNativeComponent';
import type {MetadataControllerSnapshot} from '../src/metadata/metadataController';

function props(): NativeSettingsProps {
  return {miniPlayerEnabled: true, miniPlayerReady: true, miniPlayerIssue: '', onMiniPlayerEnabledChange: jest.fn(),dark: false, accent: '#007AFF', appearance: 'system', appearanceIssue: '', reduceTransparency: false, systemReduceTransparency: false,
    transparencyPreferenceIssue: '', showContinue: true, homePreferenceIssue: '', metadataReady: false, metadataInitError: '读取失败',
    metadataSnapshot: {state: {automatic: false, records: {}}, queueCount: 0} as MetadataControllerSnapshot,
    resetCatalogDisabled: false, resetCatalogMessage: '', licenseCount: 12, bottomInset: 90, detailBottomInset: 0,
    onAppearanceChange: jest.fn(), onReduceTransparencyChange: jest.fn(), onShowContinueChange: jest.fn(), onReopenBehaviorChange: jest.fn(),
    onAutoNextChange: jest.fn(), onTouchGesturesChange: jest.fn(), onAutomaticMetadataChange: jest.fn(), onRetryMetadataInitialization: jest.fn(),
    onRetryMetadata: jest.fn(), onResetCatalog: jest.fn(), onLicense: jest.fn(), onDetailChange: jest.fn()};
}
beforeEach(async () => {await AsyncStorage.clear();});
async function mount(p: NativeSettingsProps) {
  let renderer!: TestRenderer.ReactTestRenderer;
  await act(async () => {renderer = TestRenderer.create(<NativeSettings {...p}/>); await new Promise<void>(resolve => setImmediate(resolve));});
  const native = () => renderer.root.findByType(NativeSettingsView);
  const event = async (type: string, id: string, value = false, depth = 1) => act(() => native().props.onSettingsEvent?.({nativeEvent: {type, id, value, depth}} as never));
  return {renderer, native, event};
}
test('seven categories preserve controlled actions, errors, AI subtitles and disabled safety', async () => {
  const p = props(), {renderer, native, event} = await mount(p);
  const model = JSON.parse(native().props.modelJson!);
  expect(model.map((c: {title: string}) => c.title)).toEqual(['外观', '播放', '首页', 'AI 字幕', '媒体记录', '资料匹配', '关于']);
  expect(model.map((c: {group: string}) => c.group)).toEqual(['使用偏好', '使用偏好', '使用偏好', '使用偏好', '媒体与资料', '媒体与资料', '应用']);
  expect(model[3].id).toBe('aiSubtitles');
  expect(model[3].rows.find((row: {id: string}) => row.id === 'aiModel').disabled).toBe(true);
  expect(model[5].rows.find((row: {id: string}) => row.id === 'metadataInit').detail).toBe('读取失败');
  expect(model[1].rows.find((row: {id: string}) => row.id === 'externalSubtitleInfo').kind).toBe('info');
  await event('action', 'reset'); expect(p.onResetCatalog).toHaveBeenCalledTimes(1); // existing confirm callback, never direct storage clearing
  await event('toggle', 'automatic', true); expect(p.onAutomaticMetadataChange).not.toHaveBeenCalled();
  await event('action', 'license'); expect(p.onLicense).toHaveBeenCalledTimes(1);
  await event('action', 'externalSubtitleInfo'); await event('action', 'unknown');
  await act(() => renderer.update(<NativeSettings {...p} resetCatalogDisabled/>));
  await event('action', 'reset'); expect(p.onResetCatalog).toHaveBeenCalledTimes(1);
  await event('navigation', '', false, 1); await event('navigation', '', false, 0); await event('navigation', '', false, 8);
  expect((p.onDetailChange as jest.Mock).mock.calls).toEqual([[1], [0]]);
  await act(() => renderer.unmount());
});
test('native menu options ignore unknown selections and retain valid player storage and callback semantics', async () => {
  const p = props(), {renderer, native, event} = await mount(p);
  try {
    const model = JSON.parse(native().props.modelJson!);
    expect(model[0].rows[0].options).toEqual([
      {id: 'system', title: '跟随系统', selected: true},
      {id: 'light', title: '浅色', selected: false},
      {id: 'dark', title: '深色', selected: false},
    ]);
    await event('select', 'theme:unknown', true);
    await event('select', 'theme', true);
    expect(p.onAppearanceChange).not.toHaveBeenCalled();
    await event('select', 'theme:dark', true);
    expect(p.onAppearanceChange).toHaveBeenCalledWith('dark');
    await event('select', 'reopen:ask', true);
    expect(p.onReopenBehaviorChange).toHaveBeenCalledWith('ask');
    await event('select', 'rate:1.5', true);
    await event('select', 'fit:fill', true);
    await event('toggle', 'autoNext', true);
    expect(p.onAutoNextChange).toHaveBeenCalledWith(true);
    await act(async () => {await new Promise<void>(resolve => setImmediate(resolve));});
    expect(JSON.parse((await AsyncStorage.getItem('@orvex/settings/player-controls/v1'))!)).toMatchObject({reopen: 'ask', rate: 1.5, fit: 'fill', autoNext: true});
  } finally {await act(() => renderer.unmount());}
});

test('root and detail keep independently supplied tab and floating-player occupancy', async () => {
  const p = props(), {renderer, native} = await mount(p);
  expect(native().props.bottomInset).toBe(90); expect(native().props.detailBottomInset).toBe(0);
  await act(() => renderer.update(<NativeSettings {...p} bottomInset={180} detailBottomInset={180}/>));
  expect(native().props.bottomInset).toBe(180); expect(native().props.detailBottomInset).toBe(180);
  await act(() => renderer.unmount());
});

test('AI subtitle category forwards preferences, model actions and cleanup when native module exists', async () => {
  const {NativeModules} = require('react-native');
  const {defaultAISubtitleRuntimeState} = require('../src/subtitles/aiSubtitles');
  const mockState = {
    ...defaultAISubtitleRuntimeState(),
    totalDownloadedBytes: 190_000_000,
    models: defaultAISubtitleRuntimeState().models.map((item: {id: string}, idx: number) =>
      idx === 0 ? {...item, status: 'downloaded', downloadedBytes: 190_000_000} : item,
    ),
  };
  const bridge = {
    getState: jest.fn().mockResolvedValue(mockState),
    setPreferences: jest.fn().mockResolvedValue({...mockState, mirrorSource: 'huggingface'}),
    downloadModel: jest.fn().mockResolvedValue(mockState),
    cancelDownload: jest.fn().mockResolvedValue(mockState),
    deleteModel: jest.fn().mockResolvedValue(mockState),
    clearAllModels: jest.fn().mockResolvedValue(defaultAISubtitleRuntimeState()),
    cancelGeneration: jest.fn().mockResolvedValue(mockState),
    addListener: jest.fn(),
    removeListeners: jest.fn(),
  };
  NativeModules.OrvexAISubtitles = bridge;
  try {
    const p = props(), {renderer, native, event} = await mount(p);
    const model = JSON.parse(native().props.modelJson!);
    const aiCat = model.find((c: {id: string}) => c.id === 'aiSubtitles');
    expect(aiCat.rows.find((row: {id: string}) => row.id === 'aiModel').disabled).toBe(false);
    expect(aiCat.rows.find((row: {id: string}) => row.id === 'aiTranslationModel').disabled).toBe(false);
    expect(aiCat.rows.find((row: {id: string}) => row.id === 'aiClearModels').destructive).toBe(true);

    await event('select', 'aiMirrorSource:huggingface');
    expect(bridge.setPreferences).toHaveBeenCalledWith({mirrorSource: 'huggingface'});
    await event('select', 'aiTranslationModel:qwen2.5-3b-q4');
    expect(bridge.setPreferences).toHaveBeenCalledWith({translationModelId: 'qwen2.5-3b-q4'});
    await event('select', 'aiOutputMode:chinese');
    expect(bridge.setPreferences).toHaveBeenCalledWith({outputMode: 'chinese'});
    await event('action', 'aiModelAction:kotoba-v2-q5_0');
    expect(bridge.downloadModel).toHaveBeenCalledWith('kotoba-v2-q5_0');
    await event('action', 'aiTranslationModelAction:hy-mt-1.8b-q4');
    expect(bridge.downloadModel).toHaveBeenCalledWith('hy-mt-1.8b-q4');
    await event('action', 'aiClearModels');
    expect(bridge.clearAllModels).toHaveBeenCalledTimes(1);
    await act(() => renderer.unmount());
  } finally {
    delete NativeModules.OrvexAISubtitles;
  }
});
