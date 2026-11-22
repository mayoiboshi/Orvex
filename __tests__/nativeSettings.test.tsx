import React from 'react';
import TestRenderer, {act} from 'react-test-renderer';
import {ActionSheetIOS} from 'react-native';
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
test('six categories preserve controlled actions, errors and disabled safety without adding subtitle settings', async () => {
  const p = props(), {renderer, native, event} = await mount(p);
  const model = JSON.parse(native().props.modelJson!);
  expect(model.map((c: {title: string}) => c.title)).toEqual(['外观', '播放', '首页', '媒体记录', '资料匹配', '关于']);
  expect(model.map((c: {group: string}) => c.group)).toEqual(['使用偏好', '使用偏好', '使用偏好', '媒体与资料', '媒体与资料', '应用']);
  expect(model[4].rows.find((row: {id: string}) => row.id === 'metadataInit').detail).toBe('读取失败');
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
test('native options cancel without mutation and valid choices retain player storage and callback semantics', async () => {
  const p = props(), {renderer, event} = await mount(p);
  const sheet = jest.spyOn(ActionSheetIOS, 'showActionSheetWithOptions').mockImplementation(() => {});
  try {
    await event('action', 'theme');
    expect(sheet.mock.calls.at(-1)?.[0].options).toEqual(['✓ 跟随系统', '浅色', '深色', '取消']);
    await act(() => sheet.mock.calls.at(-1)![1](3)); expect(p.onAppearanceChange).not.toHaveBeenCalled();
    await act(() => sheet.mock.calls.at(-1)![1](2)); expect(p.onAppearanceChange).toHaveBeenCalledWith('dark');
    await event('action', 'reopen'); await act(() => sheet.mock.calls.at(-1)![1](1));
    expect(p.onReopenBehaviorChange).toHaveBeenCalledWith('ask');
    await event('toggle', 'autoNext', true); expect(p.onAutoNextChange).toHaveBeenCalledWith(true);
    await act(async () => {await new Promise<void>(resolve => setImmediate(resolve));});
    expect(JSON.parse((await AsyncStorage.getItem('@orvex/settings/player-controls/v1'))!)).toMatchObject({reopen: 'ask', autoNext: true});
  } finally {sheet.mockRestore(); await act(() => renderer.unmount());}
});

test('root and detail keep independently supplied tab and floating-player occupancy', async () => {
  const p = props(), {renderer, native} = await mount(p);
  expect(native().props.bottomInset).toBe(90); expect(native().props.detailBottomInset).toBe(0);
  await act(() => renderer.update(<NativeSettings {...p} bottomInset={180} detailBottomInset={180}/>));
  expect(native().props.bottomInset).toBe(180); expect(native().props.detailBottomInset).toBe(180);
  await act(() => renderer.unmount());
});
