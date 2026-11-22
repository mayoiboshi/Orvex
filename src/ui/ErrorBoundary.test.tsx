import React from 'react';
import {Text} from 'react-native';
import ReactTestRenderer, {act} from 'react-test-renderer';
import {ErrorBoundary} from './ErrorBoundary';

function Boom({shouldThrow}: {shouldThrow: boolean}) {
  if (shouldThrow) throw new Error('render failure');
  return <Text>Recovered</Text>;
}

describe('ErrorBoundary', () => {
  test('catches render errors, invokes onError, and recovers when reset', async () => {
    const spy = jest.spyOn(console, 'error').mockImplementation(() => {});
    const onError = jest.fn();
    const onRecover = jest.fn();
    let shouldThrow = true;
    let renderer!: ReactTestRenderer.ReactTestRenderer;
    await act(() => {
      renderer = ReactTestRenderer.create(
        <ErrorBoundary title="播放器异常" actionLabel="返回" onError={onError} onRecover={onRecover}>
          <Boom shouldThrow={shouldThrow} />
        </ErrorBoundary>,
      );
    });
    try {
      expect(onError).toHaveBeenCalledTimes(1);
      const fallback = renderer.root.findByProps({testID: 'error-boundary-fallback'});
      expect(fallback).toBeTruthy();
      shouldThrow = false;
      const button = renderer.root.findByProps({accessibilityLabel: '返回'});
      await act(() => {
        button.props.onPress();
      });
      expect(onRecover).toHaveBeenCalledTimes(1);
    } finally {
      await act(() => renderer.unmount());
      spy.mockRestore();
    }
  });
});
