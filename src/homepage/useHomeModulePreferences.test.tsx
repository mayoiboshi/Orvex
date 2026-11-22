import React from 'react';
import TestRenderer, {act} from 'react-test-renderer';
import AsyncStorage from '@react-native-async-storage/async-storage';
import {useHomeModulePreferences} from './homeModulePreferences';
import {defaultHomeModules} from './homeModules';
let current: ReturnType<typeof useHomeModulePreferences>;
function Harness() { current = useHomeModulePreferences(); return null; }
const get = AsyncStorage.getItem as jest.Mock;
const set = AsyncStorage.setItem as jest.Mock;
beforeEach(() => { get.mockReset().mockResolvedValue(null); set.mockReset().mockResolvedValue(undefined); });
test('loads before save, preserves layout on failure, retries exact draft and restores on remount', async () => {
  let tree!: TestRenderer.ReactTestRenderer;
  await act(async () => { tree = TestRenderer.create(<Harness />); });
  expect(current.loaded).toBe(true); expect(set).not.toHaveBeenCalled();
  const changed = defaultHomeModules().reverse(); changed[0].visible = false;
  set.mockRejectedValueOnce(new Error('full'));
  let success = true;
  await act(async () => { success = await current.update(changed); });
  expect(success).toBe(false); expect(current.modules).toEqual(defaultHomeModules()); expect(current.error).toBeTruthy();
  await act(async () => { success = await current.retry(); });
  expect(success).toBe(true); expect(current.modules).toEqual(changed); expect(current.error).toBeNull();
  const disk = set.mock.calls.at(-1)![1];
  await act(async () => { tree.unmount(); });
  get.mockResolvedValue(disk);
  await act(async () => { tree = TestRenderer.create(<Harness />); });
  expect(current.modules).toEqual(changed); await act(async () => { tree.unmount(); });
});
test('read failure disables writes and retry reads disk before editing', async () => {
  get.mockRejectedValueOnce(new Error('unavailable'));
  let tree!: TestRenderer.ReactTestRenderer;
  await act(async () => { tree = TestRenderer.create(<Harness />); });
  expect(current.loaded).toBe(false);
  await act(async () => { expect(await current.update(defaultHomeModules())).toBe(false); });
  expect(set).not.toHaveBeenCalled();
  await act(async () => { await current.retry(); });
  expect(current.loaded).toBe(true); expect(current.error).toBeNull();
  await act(async () => { tree.unmount(); });
});
