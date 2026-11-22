import React from 'react';
import Renderer, {act} from 'react-test-renderer';
import {IMPORT_TOAST_MS, ImportToast} from './ImportToast';

test('a new import replaces the old dismissal timer and does not intercept touch', async () => {
  jest.useFakeTimers();
  const onExpire = jest.fn();
  const first = {added: 2, alreadyImported: 0};
  const replacement = {added: 0, alreadyImported: 1};
  const toast = (counts: typeof first) => (
    <ImportToast counts={counts} bottom={92} foreground="#FFF" secondary="#AAA" onExpire={onExpire} />
  );
  let renderer!: Renderer.ReactTestRenderer;
  try {
    await act(() => {renderer = Renderer.create(toast(first));});
    expect(renderer.root.findAllByProps({pointerEvents: 'none'}).length).toBeGreaterThan(0);
    await act(() => {jest.advanceTimersByTime(IMPORT_TOAST_MS / 2);});
    await act(() => renderer.update(toast(replacement)));
    await act(() => {jest.advanceTimersByTime(IMPORT_TOAST_MS / 2);});
    expect(onExpire).not.toHaveBeenCalled();
    await act(() => {jest.advanceTimersByTime(IMPORT_TOAST_MS / 2);});
    expect(onExpire).toHaveBeenCalledTimes(1);
    expect(onExpire).toHaveBeenCalledWith(replacement);
  } finally {
    if (renderer) await act(() => renderer.unmount());
    jest.useRealTimers();
  }
});
